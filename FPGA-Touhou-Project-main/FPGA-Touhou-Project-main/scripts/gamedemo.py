import pygame
import sys
import math
import random

# ==============================================================================
# 系统规格参数 (绝对对齐 游戏技术文档v2.1.md)
# ==============================================================================
SCREEN_W, SCREEN_H = 640, 480

PLAY_X_MIN, PLAY_X_MAX = 32, 416
PLAY_Y_MIN, PLAY_Y_MAX = 16, 464
PLAY_WIDTH = 384
PLAY_HEIGHT = 448

UI_X_MIN, UI_X_MAX = 436, 620
UI_Y_MIN, UI_Y_MAX = 16, 464

# 实体像素大小限制
PLAYER_W, PLAYER_H = 28, 46
PLAYER_BULLET_W, PLAYER_BULLET_H = 4, 8     # 4x8 自机子弹
BOSS_W, BOSS_H = 56, 74                     # 56x74 Boss
ENEMY_BULLET_W, ENEMY_BULLET_H = 4, 4       # 4x4 敌机子弹

PLAYER_SPEED_NORMAL = 4
PLAYER_SPEED_FOCUS = 1

# ==============================================================================
# [FPGA 移植参考] Boss 坐标查表 ROM (BOSS_TARGETS)
# 直接预设 8 个固定移动目标坐标点，避免硬件进行复杂的浮点轨迹运算
# ==============================================================================
BOSS_TARGETS = [
    (196, 43),   # 点0：初始顶端中点
    (100, 60),   # 点1：左上方
    (300, 60),   # 点2：右上方
    (140, 110),  # 点3：左中
    (260, 110),  # 点4：右中
    (196, 140),  # 点5：中下方
    (110, 140),  # 点6：左下方
    (290, 140)   # 点7：右下方
]

BOSS_MOVE_FRAMES = 45
BOSS_WAIT_FRAMES = 240                      # 默认 Boss 停滞时间 (4秒)

ST_START, ST_PLAY, ST_GAME_OVER, ST_VICTORY = 0, 1, 2, 3

# 调试弹幕模式 (按键盘 1~6 切换)
PATTERN_RUMIA_NIGHTBIRD = 1
PATTERN_CIRNO_NONSPELL = 2
PATTERN_CIRNO_FREEZE = 3
PATTERN_REMILIA_NONSPELL = 4
PATTERN_FLANDRE_NONSPELL = 5
PATTERN_FLANDRE_QED = 6

# ==============================================================================
# [FPGA 移植参考] 弹幕六 (495波纹) 的 7 个固定生成点 (对齐 FPGA 的 ROM 查表设计)
# ==============================================================================
QED_SPAWN_POINTS = [
    (32 + 96,  16 + 60),   # 点1 (128, 76)
    (32 + 288, 16 + 60),   # 点2 (320, 76)
    (32 + 192, 16 + 100),  # 点3 (224, 116)
    (32 + 60,  16 + 120),  # 点4 (92, 136)
    (32 + 324, 16 + 120),  # 点5 (356, 136)
    (32 + 128, 16 + 150),  # 点6 (160, 166)
    (32 + 256, 16 + 150)   # 点7 (288, 166)
]

# ==============================================================================
# 2. 自机与敌方子弹实体类 (支持单次反弹机制)
# ==============================================================================
class PlayerBullet:
    def __init__(self, x, y):
        self.x = x
        self.y = y
        self.vy = -8  # 自机子弹每帧上移 8 像素

    def update(self):
        self.y += self.vy

class EnemyBullet:
    def __init__(self, x, y, vx, vy, color, angle, speed, ex_flags=0, accel_x=0, accel_y=0, bounce=False, can_freeze=True):
        self.x = x
        self.y = y
        self.vx = vx
        self.vy = vy
        self.color = color
        self.original_color = color  # 完美冻结解冻时的色彩还原备份
        self.angle = angle
        self.speed = speed
        self.ex_flags = ex_flags
        self.accel_x = accel_x
        self.accel_y = accel_y
        self.bounce = bounce
        self.grazed = False
        self.can_freeze = can_freeze  # 标志是否可被完美冻结 (已解冻散开的子弹设为 False)
        self.bounce_count = 0        # 反弹计数器

    def update(self):
        # 对应源码 OnUpdate 中的 exFlags & 0x10 物理通道
        if self.ex_flags & 0x10:
            self.vx += self.accel_x
            self.vy += self.accel_y
            self.angle = math.atan2(self.vy, self.vx)
            self.speed = math.sqrt(self.vx**2 + self.vy**2)

        self.x += self.vx
        self.y += self.vy

        # 对应源码 OnUpdate 中的 exFlags & 0x400 / 0x800 墙壁反射算法
        if self.bounce:
            rel_x = self.x - PLAY_X_MIN
            rel_y = self.y - PLAY_Y_MIN

            hit_wall = False
            new_angle = self.angle
            new_x, new_y = self.x, self.y

            # 左右边界触碰反射：角度 = -角度 - pi
            if rel_x <= 0:
                hit_wall = True
                new_angle = -self.angle - math.pi
                new_x = PLAY_X_MIN
            elif rel_x >= PLAY_WIDTH - ENEMY_BULLET_W:
                hit_wall = True
                new_angle = -self.angle - math.pi
                new_x = PLAY_X_MAX - ENEMY_BULLET_W

            # 上边界触碰反射：角度 = -角度
            if rel_y <= 0:
                hit_wall = True
                new_angle = -self.angle
                new_y = PLAY_Y_MIN

            # 严格控制反弹次数逻辑 (只反弹一次)
            if hit_wall:
                if self.bounce_count < 1:
                    self.angle = (new_angle + math.pi) % (2 * math.pi) - math.pi
                    self.vx = math.cos(self.angle) * self.speed
                    self.vy = math.sin(self.angle) * self.speed
                    self.x = new_x
                    self.y = new_y
                    self.bounce_count += 1
                else:
                    self.bounce = False  # 第二次碰墙，不产生位移修改直接飞出

# ==============================================================================
# 3. 仿真主框架与弹幕发生引擎
# ==============================================================================
class TouhouFPGADebugger:
    def __init__(self):
        pygame.init()
        self.screen = pygame.display.set_mode((SCREEN_W, SCREEN_H))
        pygame.display.set_caption("Touhou Source-Code Precise Emulator v2.3")
        self.clock = pygame.time.Clock()
        self.font_s = pygame.font.SysFont("Consolas", 14)
        self.font_l = pygame.font.SysFont("Consolas", 24)
        self.reset_game()

    def reset_game(self):
        self.game_state = ST_START
        self.score = 0
        self.graze = 0
        self.lives = 3
        self.paused = False

        self.player_x = 208
        self.player_y = 400
        self.player_inv_cnt = 0

        # Boss 二维插值状态机
        self.boss_x = 196
        self.boss_y = 43
        self.boss_hp = 600
        self.boss_dir_right = True
        self.boss_dir_down = True
        self.boss_move_active = False
        self.boss_move_timer = BOSS_WAIT_FRAMES
        self.boss_anim_timer = 0
        self.prev_boss_move_active = False
        
        # FPGA插值：记录插值起点与终点坐标
        self.boss_start_x = 196
        self.boss_start_y = 43
        self.boss_dest_x = 196
        self.boss_dest_y = 43

        self.enemy_bullets = []
        self.player_bullets = []
        self.player_shoot_cd = 0

        self.active_pattern = PATTERN_RUMIA_NIGHTBIRD
        self.pattern_timer = 0
        
        # 蕾米莉亚三非状态数据
        self.remilia_angle = 0.0
        self.remilia_dir = 1
        
        # 芙兰朵露一非状态数据
        self.flandre_wave_timer = 0

        # [FPGA 移植参考] 弹幕六固定点 FSM State
        self.qed_point_idx = 0

    # 对应 SpawnSingleBullet 核心算法
    def zun_spawn_single_bullet(self, bx, by, count1, count2, speed1, speed2, angle1, angle2, aim_mode, idx1, idx2, target_angle):
        bullet_angle = 0.0
        
        if count2 > 1:
            bullet_speed = speed1 - (speed1 - speed2) * idx2 / count2
        else:
            bullet_speed = speed1

        # 1. 扇形弹与自机狙扇形分支 (FAN / FAN_AIMED)
        if aim_mode in [0, 1]:
            if (count1 & 1) != 0:
                bullet_angle = ((idx1 + 1) // 2) * angle2
            else:
                bullet_angle = (idx1 // 2) * angle2 + angle2 * 0.5
            
            if (idx1 & 1) != 0:
                bullet_angle *= -1.0
            
            if aim_mode == 0:  # FAN_AIMED
                bullet_angle += target_angle
            bullet_angle += angle1

        # 2. 环形弹与自机狙环形分支 (CIRCLE / CIRCLE_AIMED)
        elif aim_mode in [2, 3]:
            if aim_mode == 2:  # CIRCLE_AIMED
                bullet_angle += target_angle
            bullet_angle += idx1 * (2 * math.pi) / count1
            bullet_angle += idx2 * angle2 + angle1

        # 3. 交错偏移环 (OFFSET_CIRCLE)
        elif aim_mode in [4, 5]:
            if aim_mode == 4:  # OFFSET_CIRCLE_AIMED
                bullet_angle += target_angle
            bullet_angle += math.pi / count1
            bullet_angle += idx1 * (2 * math.pi) / count1
            bullet_angle += angle1

        # 4. 随机弹 (RANDOM)
        elif aim_mode == 8:
            bullet_angle = random.uniform(angle1 - angle2, angle1 + angle2)
            bullet_speed = random.uniform(speed2, speed1)

        bullet_angle = (bullet_angle + math.pi) % (2 * math.pi) - math.pi
        vx = math.cos(bullet_angle) * bullet_speed
        vy = math.sin(bullet_angle) * bullet_speed

        return vx, vy, bullet_angle, bullet_speed

    def spawn_pattern_bullets(self):
        self.pattern_timer += 1
        bx = self.boss_x + BOSS_W // 2
        by = self.boss_y + BOSS_H // 2
        px = self.player_x + PLAYER_W // 2
        py = self.player_y + PLAYER_H // 2
        target_angle = math.atan2(py - by, px - bx)

        # ----------------------------------------------------------------------
        # Pattern 1: 露米娅夜符 (自机静止，偏左/偏右精准瞄准第二列算法)
        # ----------------------------------------------------------------------
        if self.active_pattern == PATTERN_RUMIA_NIGHTBIRD:
            self.boss_move_active = False
            self.boss_x, self.boss_y = 196, 43
            
            # === [COLOR CONFIGURATION - PATTERN 1] ===
            # (147, 112, 219) 薰衣草紫 -> FPGA Verilog 对齐: 12'h97D (147//16=9, 112//16=7, 219//16=13)
            # (255, 105, 180) 樱花粉     -> FPGA Verilog 对齐: 12'hF6B (255//16=15, 105//16=6, 180//16=11)
            bullet_color_left = (147, 112, 219)
            bullet_color_right = (255, 105, 180)

            # === [TUNING PARAMETER - PATTERN 1 (露米娅)] ===
            # cycle 使用零偏置公式保证刚切换时不会丢掉第一排发射
            cycle = (self.pattern_timer - 1) % 120  
            angle2_val = 0.15                  # 扇形间距
            bul_speed = 3.0                    # 弹幕飞行速度

            # 偏左射击：右数第二列 (idx1=1) 必须精确指向玩家
            if cycle in [0, 15]:
                count1, count2 = 5, 1
                for i in range(count1):
                    vx, vy, angle, speed = self.zun_spawn_single_bullet(
                        bx, by, count1, count2, bul_speed, bul_speed, angle2_val, angle2_val, 0, i, 0, target_angle
                    )
                    self.enemy_bullets.append(EnemyBullet(bx, by, vx, vy, bullet_color_left, angle, speed))
            
            # 偏右射击：左数第二列 (idx1=2) 必须精确指向玩家
            elif cycle in [60, 75]:
                count1, count2 = 5, 1
                for i in range(count1):
                    vx, vy, angle, speed = self.zun_spawn_single_bullet(
                        bx, by, count1, count2, bul_speed, bul_speed, -angle2_val, angle2_val, 0, i, 0, target_angle
                    )
                    self.enemy_bullets.append(EnemyBullet(bx, by, vx, vy, bullet_color_right, angle, speed))

        # ----------------------------------------------------------------------
        # Pattern 2: 琪露诺一非 (自机狙两波，刚切换不会丢失第一波)
        # ----------------------------------------------------------------------
        elif self.active_pattern == PATTERN_CIRNO_NONSPELL:
            # === [COLOR CONFIGURATION - PATTERN 2] ===
            # (0, 191, 255)   深天蓝 -> FPGA Verilog 对齐: 12'h0BF (0//16=0, 191//16=11, 255//16=15)
            # (30, 144, 255)  道奇蓝 -> FPGA Verilog 对齐: 12'h19F (30//16=1, 144//16=9, 255//16=15)
            bullet_color_aim = (0, 191, 255)
            bullet_color_ring = (30, 144, 255)

            # === [TUNING PARAMETER - PATTERN 2 (琪露诺非符)] ===
            # aim_cycle 使用零偏置公式，修复首帧不发射追踪弹的漏帧现象
            aim_cycle = (self.pattern_timer - 1) % 90   
            angle2_val = 0.32                     # 追踪夹角（值越大自机躲避间距越宽）
            aim_speed = 3.5                       # 追踪弹射击速度

            if aim_cycle in [0, 12]:  # 刚好发射 2 波自机狙，随后大停顿
                count1, count2 = 3, 1
                for i in range(count1):
                    vx, vy, angle, speed = self.zun_spawn_single_bullet(
                        bx, by, count1, count2, aim_speed, aim_speed, 0.0, angle2_val, 0, i, 0, target_angle
                    )
                    self.enemy_bullets.append(EnemyBullet(bx, by, vx, vy, bullet_color_aim, angle, speed))
            
            # 圆形环每 40 帧均分
            if self.pattern_timer % 40 == 0:
                count1, count2 = 16, 1
                for i in range(count1):
                    vx, vy, angle, speed = self.zun_spawn_single_bullet(
                        bx, by, count1, count2, 2.0, 2.0, 0.0, 0.0, 3, i, 0, target_angle
                    )
                    self.enemy_bullets.append(EnemyBullet(bx, by, vx, vy, bullet_color_ring, angle, speed))

        # ----------------------------------------------------------------------
        # Pattern 3: 琪露诺完美冻结 (限制 6 颗狙击 + 冰结保护生效)
        # ----------------------------------------------------------------------
        elif self.active_pattern == PATTERN_CIRNO_FREEZE:
            # === [COLOR CONFIGURATION - PATTERN 3] ===
            # 散落阶段七彩子弹池
            # (255, 105, 180) 樱花粉   -> FPGA 对齐: 12'hF6B (255//16=15, 105//16=6, 180//16=11)
            # (0, 255, 255)   青色     -> FPGA 对齐: 12'h0FF (0//16=0, 255//16=15, 255//16=15)
            # (255, 165, 0)   橙色     -> FPGA 对齐: 12'hFA0 (255//16=15, 165//16=10, 0//16=0)
            # (50, 205, 50)   酸橙绿   -> FPGA 对齐: 12'h3CD (50//16=3, 205//16=12, 50//16=3)
            # (220, 240, 255) 冰雪白/蓝 -> FPGA 对齐: 12'hDFF (220//16=13, 240//16=15, 255//16=15)
            # (0, 0, 255)     纯深蓝   -> FPGA 对齐: 12'h00F (0//16=0, 0//16=0, 255//16=15)
            scatter_colors = [(255, 105, 180), (0, 255, 255), (255, 165, 0), (50, 205, 50)]
            color_frozen = (220, 240, 255)
            color_aim_stream = (0, 0, 255)

            # === [TUNING PARAMETER - PATTERN 3 (完美冻结)] ===
            cycle = self.pattern_timer % 240  # 240 帧大周期
            
            if cycle < 80 and cycle % 6 == 0:
                for i in range(3):
                    vx, vy, angle, speed = self.zun_spawn_single_bullet(
                        bx, by, 1, 1, 3.0, 1.0, 0.0, math.pi, 8, i, 0, target_angle
                    )
                    self.enemy_bullets.append(EnemyBullet(bx, by, vx, vy, random.choice(scatter_colors), angle, speed, can_freeze=True))
            
            # 冻结时刻
            elif cycle == 100:
                for b in self.enemy_bullets:
                    if b.can_freeze:
                        b.vx, b.vy = 0.0, 0.0
                        b.speed = 0.0
                        b.color = color_frozen
            
            # 限制精确发射 6 颗单发追踪流弹
            elif 110 <= cycle <= 160 and cycle % 10 == 0:
                vx, vy, angle, speed = self.zun_spawn_single_bullet(
                    bx, by, 1, 1, 4.5, 4.5, 0.0, 0.0, 0, 0, 0, target_angle
                )
                self.enemy_bullets.append(EnemyBullet(bx, by, vx, vy, color_aim_stream, angle, speed, can_freeze=False))
            
            # 解冻爆裂并永久取消冰结资格
            elif cycle == 200:
                for b in self.enemy_bullets:
                    if b.color == color_frozen:
                        accel_angle = random.uniform(-math.pi, math.pi)
                        b.vx = math.cos(accel_angle) * 0.01
                        b.vy = math.sin(accel_angle) * 0.01
                        b.ex_flags |= 0x10
                        b.accel_x = math.cos(accel_angle) * 0.03
                        b.accel_y = math.sin(accel_angle) * 0.03
                        b.color = b.original_color  # 还原彩色
                        b.can_freeze = False        # 免疫下一次循环冰结

        # ----------------------------------------------------------------------
        # Pattern 4: 大小三非 (双重十字旋转偏转大幅提速)
        # ----------------------------------------------------------------------
        elif self.active_pattern == PATTERN_REMILIA_NONSPELL:
            if not self.boss_move_active:
                # === [COLOR CONFIGURATION - PATTERN 4] ===
                # (220, 20, 60)  猩红     -> FPGA 对齐: 12'hD13 (220//16=13, 20//16=1, 60//16=3)
                # (255, 140, 0)  深橙黄   -> FPGA 对齐: 12'hF80 (255//16=15, 140//16=8, 0//16=0)
                color_cross_1 = (220, 20, 60)
                color_cross_2 = (255, 140, 0)

                # === [TUNING PARAMETER - PATTERN 4 (大小三非)] ===
                fire_interval = 8                     # 发射密度（值越大子弹间距越大）
                spin_speed = 0.35                     # 自转速度（越大旋转越急剧）
                bul_speed = 3.0                       # 飞刀子弹飞行速率

                if self.pattern_timer % fire_interval == 0:
                    self.remilia_angle += spin_speed * self.remilia_dir
                    
                    for i in range(4):
                        # 第一重十字螺旋 (正方向)
                        vx, vy, angle, speed = self.zun_spawn_single_bullet(
                            bx, by, 4, 1, bul_speed, bul_speed, self.remilia_angle, 0.0, 3, i, 0, target_angle
                        )
                        self.enemy_bullets.append(EnemyBullet(bx, by, vx, vy, color_cross_1, angle, speed))
                        
                        # 第二重十字螺旋 (错位错角 0.25 弧度)
                        vx, vy, angle, speed = self.zun_spawn_single_bullet(
                            bx, by, 4, 1, bul_speed, bul_speed, self.remilia_angle + 0.25, 0.0, 3, i, 0, target_angle
                        )
                        self.enemy_bullets.append(EnemyBullet(bx, by, vx, vy, color_cross_2, angle, speed))

        # ----------------------------------------------------------------------
        # Pattern 5: 芙兰朵露一非 (固定大间隔发射双圆环弹幕，移动中也发射)
        # ----------------------------------------------------------------------
        elif self.active_pattern == PATTERN_FLANDRE_NONSPELL:
            # === [COLOR CONFIGURATION - PATTERN 5] ===
            # (255, 0, 0)    纯红     -> FPGA 对齐: 12'hF00 (255//16=15, 0//16=0, 0//16=0)
            # (50, 205, 50)  酸橙绿   -> FPGA 对齐: 12'h3CD (50//16=3, 205//16=12, 50//16=3)
            color_ring_1 = (255, 0, 0)
            color_ring_2 = (50, 205, 50)

            # === [TUNING PARAMETER - PATTERN 5 (芙兰朵露一非)] ===
            # 以下参数用于控制以固定间隔发射双圆环弹幕的时序和形态，无论 Boss 是否移动，都会循环进行：
            group_interval = 60                  # 每组双圆环发射的间隔帧数
            wave_delay = 10                       # 这一组里，第一环和第二环发射之间的延迟帧数
            ring_count = 20                       # 每一圈的子弹数量
            speed1_val = 2.4                      # 第一圈圆形弹幕子弹速度
            speed2_val = 2.4                      # 第二圈圆形弹幕子弹速度

            sub_cycle = (self.pattern_timer - 1) % group_interval
            
            # 发射第一圈圆形弹幕
            if sub_cycle == 0:
                for i in range(ring_count):
                    vx, vy, angle, speed = self.zun_spawn_single_bullet(
                        bx, by, ring_count, 1, speed1_val, speed1_val, 0.0, 0.0, 3, i, 0, target_angle
                    )
                    self.enemy_bullets.append(EnemyBullet(bx, by, vx, vy, color_ring_1, angle, speed))
                    
            # 发射第二圈圆形弹幕 (延迟 wave_delay 帧后发射)
            elif sub_cycle == wave_delay:
                for i in range(ring_count):
                    vx, vy, angle, speed = self.zun_spawn_single_bullet(
                        bx, by, ring_count, 1, speed2_val, speed2_val, 0.0, 0.0, 3, i, 0, target_angle
                    )
                    self.enemy_bullets.append(EnemyBullet(bx, by, vx, vy, color_ring_2, angle, speed))

        # ----------------------------------------------------------------------
        # Pattern 6: Q.E.D. 495波纹 (Boss不移动 + 固定生成点)
        # ----------------------------------------------------------------------
        elif self.active_pattern == PATTERN_FLANDRE_QED:
            # 强制 Boss 在该弹幕下静止
            self.boss_move_active = False
            self.boss_x, self.boss_y = 196, 43
            
            # === [COLOR CONFIGURATION - PATTERN 6] ===
            # 交替使用的波纹子弹颜色 (奇数子弹/偶数子弹)
            # (255, 69, 0)   红橙色   -> FPGA 对齐: 12'hF40 (255//16=15, 69//16=4, 0//16=0)
            # (30, 144, 255) 道奇蓝   -> FPGA 对齐: 12'h19F (30//16=1, 144//16=9, 255//16=15)
            color_odd = (255, 69, 0)
            color_even = (30, 144, 255)

            # === [TUNING PARAMETER - PATTERN 6 (495波纹)] ===
            fire_interval = 60                    # 固定波纹大间隔发射（每 60 帧发射一次）
            qed_bullet_count = 12                 # 环状弹幕每次发射的子弹数（密度可通过此参数直接修改）
            bul_speed = 2.0                       # 涟漪扩散速度

            if self.pattern_timer % fire_interval == 0:
                self.qed_point_idx = (self.qed_point_idx + 1) % 7
                ripple_x, ripple_y = QED_SPAWN_POINTS[self.qed_point_idx]

                for i in range(qed_bullet_count):
                    vx, vy, angle, speed = self.zun_spawn_single_bullet(
                        ripple_x, ripple_y, qed_bullet_count, 1, bul_speed, bul_speed, 0.0, 0.0, 3, i, 0, target_angle
                    )
                    color = color_odd if i % 2 == 0 else color_even
                    self.enemy_bullets.append(EnemyBullet(
                        ripple_x, ripple_y, vx, vy, color, angle, speed, bounce=True
                    ))

    def update_physics(self):
        if self.game_state != ST_PLAY or self.paused:
            return

        if self.player_inv_cnt > 0:
            self.player_inv_cnt -= 1

        # === [TUNING PARAMETER - MOVEMENT DELAY (芙兰朵露一非)] ===
        # 缩短停驻冷却：上一轮和下一轮移动的等待间隔由 240 帧压缩至仅 120 帧，加速移动周转
        wait_limit = 120 if self.active_pattern == PATTERN_FLANDRE_NONSPELL else BOSS_WAIT_FRAMES

        # Boss 二维节奏巡航核心逻辑
        if self.boss_hp > 0:
            if self.boss_move_active:
                if self.boss_move_timer == 0:
                    self.boss_move_active = False
                    self.boss_move_timer = wait_limit
                else:
                    self.boss_move_timer -= 1
                    
                    # === [FPGA 移植插值核心算法] ===
                    # 线性插值（Linear Interpolation）公式：
                    # 当前位置 = 起点 + (终点 - 起点) * (当前步骤 / 总步长)
                    step_count = BOSS_MOVE_FRAMES - self.boss_move_timer
                    self.boss_x = self.boss_start_x + (self.boss_dest_x - self.boss_start_x) * (step_count / BOSS_MOVE_FRAMES)
                    self.boss_y = self.boss_start_y + (self.boss_dest_y - self.boss_start_y) * (step_count / BOSS_MOVE_FRAMES)
            else:
                if self.boss_move_timer == 0:
                    self.boss_move_active = True
                    self.boss_move_timer = BOSS_MOVE_FRAMES
                    
                    # === [FPGA 移植查表核心] ===
                    # 开始移动时，记录当前坐标为插值起点
                    self.boss_start_x = self.boss_x
                    self.boss_start_y = self.boss_y
                    
                    # 自动过滤当前点，保证选择的新目标点一定会产生实际轨迹位移
                    possible_targets = [t for t in BOSS_TARGETS if t != (self.boss_x, self.boss_y)]
                    self.boss_dest_x, self.boss_dest_y = random.choice(possible_targets if possible_targets else BOSS_TARGETS)
                else:
                    self.boss_move_timer -= 1
            self.boss_anim_timer = (self.boss_anim_timer + 1) % 32

        # 状态切换检测：每次完成一次完整位移（即由移动状态切换至静止状态时）反转螺旋自转偏角方向
        if self.boss_move_active != self.prev_boss_move_active:
            if not self.boss_move_active:  # 刚刚结束移动并停下，触发旋转方向切换
                self.remilia_dir *= -1
            if not self.boss_move_active:
                self.flandre_wave_timer = 0
            
        self.prev_boss_move_active = self.boss_move_active

        self.spawn_pattern_bullets()

        if self.boss_hp > 0:
            self.score += 1

        # 自机子弹物理
        for pb in self.player_bullets[:]:
            pb.update()
            pb_rect = pygame.Rect(pb.x, pb.y, PLAYER_BULLET_W, PLAYER_BULLET_H)
            boss_rect = pygame.Rect(self.boss_x, self.boss_y, BOSS_W, BOSS_H)
            if self.boss_hp > 0 and pb_rect.colliderect(boss_rect):
                self.boss_hp -= 1
                self.score += 10
                if pb in self.player_bullets:
                    self.player_bullets.remove(pb)
                if self.boss_hp <= 0:
                    self.boss_hp = 0
                    self.game_state = ST_VICTORY
                    self.enemy_bullets.clear()
            elif pb.y < PLAY_Y_MIN:
                if pb in self.player_bullets:
                    self.player_bullets.remove(pb)

        # 判定点
        px_hitbox = pygame.Rect(self.player_x + 10, self.player_y + 18, 12, 12)
        px_grazebox = pygame.Rect(self.player_x, self.player_y, PLAYER_W, PLAYER_H)

        for eb in self.enemy_bullets[:]:
            eb.update()
            eb_rect = pygame.Rect(eb.x, eb.y, ENEMY_BULLET_W, ENEMY_BULLET_H)

            if px_hitbox.colliderect(eb_rect):
                if self.player_inv_cnt == 0:
                    self.lives -= 1
                    self.score = max(0, self.score - 1000)
                    self.player_x, self.player_y = 208, 400
                    self.player_inv_cnt = 120
                    if eb in self.enemy_bullets:
                        self.enemy_bullets.remove(eb)
                    if self.lives <= 0:
                        self.game_state = ST_GAME_OVER
                continue

            if px_grazebox.colliderect(eb_rect):
                if not eb.grazed:
                    eb.grazed = True
                    self.graze += 1
                    self.score += 500

            if eb.x < PLAY_X_MIN - 20 or eb.x > PLAY_X_MAX + 20 or eb.y < PLAY_Y_MIN - 20 or eb.y > PLAY_Y_MAX + 20:
                if eb in self.enemy_bullets:
                    self.enemy_bullets.remove(eb)

    def handle_input(self):
        keys = pygame.key.get_pressed()
        if self.game_state == ST_PLAY and not self.paused:
            speed = PLAYER_SPEED_FOCUS if keys[pygame.K_LSHIFT] else PLAYER_SPEED_NORMAL
            if keys[pygame.K_UP] and self.player_y > PLAY_Y_MIN: self.player_y -= speed
            if keys[pygame.K_DOWN] and self.player_y < PLAY_Y_MAX - PLAYER_H: self.player_y += speed
            if keys[pygame.K_LEFT] and self.player_x > PLAY_X_MIN: self.player_x -= speed
            if keys[pygame.K_RIGHT] and self.player_x < PLAY_X_MAX - PLAYER_W: self.player_x += speed

            if keys[pygame.K_z]:
                if self.player_shoot_cd == 0:
                    if len(self.player_bullets) < 8:
                        self.player_bullets.append(PlayerBullet(self.player_x + PLAYER_W//2 - PLAYER_BULLET_W//2, self.player_y))
                        self.player_shoot_cd = 8
            if self.player_shoot_cd > 0:
                self.player_shoot_cd -= 1

    def draw_screen(self):
        self.screen.fill((10, 10, 20))
        
        if self.boss_hp > 401:
            hp_color = (0, 255, 0)
        elif self.boss_hp > 201:
            hp_color = (255, 255, 0)
        else:
            hp_color = (255, 0, 0)

        pygame.draw.rect(self.screen, (24, 24, 40), (PLAY_X_MIN, PLAY_Y_MIN, PLAY_WIDTH, PLAY_HEIGHT))
        
        # 滚动虚线背景
        bg_scroll = (pygame.time.get_ticks() // 20) % 256
        for y_offset in range(-256, PLAY_HEIGHT + 256, 256):
            py_pos = PLAY_Y_MIN + y_offset + bg_scroll
            if PLAY_Y_MIN - 256 <= py_pos <= PLAY_Y_MAX:
                pygame.draw.line(self.screen, (32, 40, 60), (PLAY_X_MIN, py_pos), (PLAY_X_MAX, py_pos), 2)

        # 自机子弹 (4x8 青色方块)
        for pb in self.player_bullets:
            pygame.draw.rect(self.screen, (0, 255, 255), (pb.x, pb.y, PLAYER_BULLET_W, PLAYER_BULLET_H))

        # 自机 (28x46 红色方块)
        if self.game_state == ST_PLAY:
            if self.player_inv_cnt == 0 or (self.player_inv_cnt % 8 < 4):
                pygame.draw.rect(self.screen, (220, 20, 60), (self.player_x, self.player_y, PLAYER_W, PLAYER_H))
                pygame.draw.rect(self.screen, (255, 255, 255), (self.player_x + PLAYER_W//2 - 2, self.player_y, 4, PLAYER_H))
            
            # 显示判定点 (精确偏右下对齐)
            if pygame.key.get_pressed()[pygame.K_LSHIFT]:
                pygame.draw.rect(self.screen, (150, 150, 150), (self.player_x + 10, self.player_y + 18, 12, 12))
                pygame.draw.rect(self.screen, (255, 0, 0), (self.player_x + 14, self.player_y + 22, 4, 4))

        # 敌机 (56x74 蓝色方块)
        if self.boss_hp > 0 and self.game_state == ST_PLAY:
            hover_y = math.sin(self.boss_anim_timer * 0.2) * 2
            pygame.draw.rect(self.screen, (30, 144, 255), (self.boss_x, self.boss_y + hover_y, BOSS_W, BOSS_H))
            pygame.draw.rect(self.screen, (255, 255, 255), (self.boss_x, self.boss_y + hover_y, BOSS_W, BOSS_H), 1)

        # 敌机子弹 (4x4 规格像素块)
        for eb in self.enemy_bullets:
            pygame.draw.rect(self.screen, eb.color, (eb.x, eb.y, ENEMY_BULLET_W, ENEMY_BULLET_H))

        pygame.draw.rect(self.screen, (255, 255, 255), (PLAY_X_MIN-1, PLAY_Y_MIN-1, PLAY_WIDTH+2, PLAY_HEIGHT+2), 1)

        # Boss 血条
        if self.boss_hp > 0 and self.game_state == ST_PLAY:
            hp_ratio = self.boss_hp / 600.0
            hp_w = int(PLAY_WIDTH * hp_ratio)
            pygame.draw.rect(self.screen, hp_color, (PLAY_X_MIN + (PLAY_WIDTH - hp_w)//2, PLAY_Y_MIN + 4, hp_w, 4))

        # UI 区域
        pygame.draw.rect(self.screen, (17, 17, 34), (UI_X_MIN, UI_Y_MIN, UI_X_MAX - UI_X_MIN, UI_Y_MAX - UI_Y_MIN))
        pygame.draw.rect(self.screen, (255, 255, 255), (UI_X_MIN-1, UI_Y_MIN-1, (UI_X_MAX-UI_X_MIN)+2, (UI_Y_MAX-UI_Y_MIN)+2), 1)
        for y_divider in [88, 136, 184]:
            pygame.draw.line(self.screen, (255, 255, 255), (UI_X_MIN + 16, y_divider), (UI_X_MAX - 16, y_divider), 1)

        color_yellow = (255, 255, 0)
        self.screen.blit(self.font_s.render("SCORE", True, (255, 255, 255)), (UI_X_MIN + 16, 25))
        self.screen.blit(self.font_l.render(f"{self.score:08}", True, color_yellow), (UI_X_MIN + 16, 45))
        self.screen.blit(self.font_l.render(f"BOSS:{self.boss_hp:03}", True, hp_color), (UI_X_MIN + 16, 100))
        self.screen.blit(self.font_l.render(f"GRAZE:{self.graze:03}", True, color_yellow), (UI_X_MIN + 16, 148))
        self.screen.blit(self.font_l.render(f"LIFE: {self.lives}", True, color_yellow), (UI_X_MIN + 16, 196))

        # 调试模式
        self.screen.blit(self.font_s.render("PATTERN SELECT [Key 1-6]:", True, (150, 150, 255)), (UI_X_MIN + 12, 250))
        patterns_list = [
            (1, "1. Rumia NightBird"),
            (2, "2. Cirno Non-Spell"),
            (3, "3. Perfect Freeze"),
            (4, "4. Remilia Vortex"),
            (5, "5. Flan Interlaced"),
            (6, "6. QED Ripple Bounce")
        ]
        for p_idx, p_name in patterns_list:
            is_active = (self.active_pattern == p_idx)
            item_color = (0, 255, 255) if is_active else (180, 180, 180)
            prefix = "=> " if is_active else "   "
            self.screen.blit(self.font_s.render(f"{prefix}{p_name}", True, item_color), (UI_X_MIN + 12, 270 + (p_idx-1)*20))

        help_inv = self.font_s.render(f"Invincibility: {self.player_inv_cnt}f" if self.player_inv_cnt > 0 else "Invincibility: OFF", True, (100, 255, 100))
        help_bullets = self.font_s.render(f"Bullets Active: {len(self.enemy_bullets)}/256", True, (255, 100, 100))
        help_keys = self.font_s.render("[Z]: Shoot | [Shift]: Slow", True, (200, 200, 200))
        help_pause = self.font_s.render("[P]: Pause | [R]: Restart", True, (200, 200, 200))
        self.screen.blit(help_inv, (UI_X_MIN + 12, 395))
        self.screen.blit(help_bullets, (UI_X_MIN + 12, 410))
        self.screen.blit(help_keys, (UI_X_MIN + 12, 430))
        self.screen.blit(help_pause, (UI_X_MIN + 12, 445))

        if self.game_state == ST_START:
            overlay = pygame.Surface((PLAY_WIDTH, PLAY_HEIGHT), pygame.SRCALPHA)
            overlay.fill((0, 0, 0, 180))
            self.screen.blit(overlay, (PLAY_X_MIN, PLAY_Y_MIN))
            self.screen.blit(self.font_l.render("START", True, (255, 255, 0)), (PLAY_X_MIN + 140, PLAY_Y_MIN + 200))
            self.screen.blit(self.font_s.render("Press [S] to Start Project", True, (255, 255, 255)), (PLAY_X_MIN + 90, PLAY_Y_MIN + 240))

        elif self.game_state == ST_GAME_OVER:
            overlay = pygame.Surface((PLAY_WIDTH, PLAY_HEIGHT), pygame.SRCALPHA)
            overlay.fill((100, 0, 0, 120))
            self.screen.blit(overlay, (PLAY_X_MIN, PLAY_Y_MIN))
            self.screen.blit(self.font_l.render("GAME OVER", True, (255, 0, 0)), (PLAY_X_MIN + 120, PLAY_Y_MIN + 200))
            self.screen.blit(self.font_s.render("Press [R] to Retry Game", True, (255, 255, 255)), (PLAY_X_MIN + 100, PLAY_Y_MIN + 240))

        elif self.game_state == ST_VICTORY:
            overlay = pygame.Surface((PLAY_WIDTH, PLAY_HEIGHT), pygame.SRCALPHA)
            overlay.fill((0, 100, 0, 120))
            self.screen.blit(overlay, (PLAY_X_MIN, PLAY_Y_MIN))
            self.screen.blit(self.font_l.render("YOU WIN", True, (0, 255, 0)), (PLAY_X_MIN + 140, PLAY_Y_MIN + 200))
            self.screen.blit(self.font_s.render("Press [R] to Restart", True, (255, 255, 255)), (PLAY_X_MIN + 110, PLAY_Y_MIN + 240))

        elif self.paused:
            overlay = pygame.Surface((PLAY_WIDTH, PLAY_HEIGHT), pygame.SRCALPHA)
            overlay.fill((0, 100, 100, 120))
            self.screen.blit(overlay, (PLAY_X_MIN, PLAY_Y_MIN))
            self.screen.blit(self.font_l.render("PAUSE", True, (0, 255, 255)), (PLAY_X_MIN + 140, PLAY_Y_MIN + 200))
            self.screen.blit(self.font_s.render("Press [P] to Resume", True, (255, 255, 255)), (PLAY_X_MIN + 110, PLAY_Y_MIN + 240))

        pygame.display.flip()

    def run(self):
        while True:
            self.clock.tick(60)
            for event in pygame.event.get():
                if event.type == pygame.QUIT:
                    pygame.quit()
                    sys.exit()
                elif event.type == pygame.KEYDOWN:
                    if event.key == pygame.K_s and self.game_state == ST_START:
                        self.game_state = ST_PLAY
                    if event.key == pygame.K_r:
                        self.reset_game()
                        self.game_state = ST_PLAY
                    if event.key == pygame.K_p and self.game_state == ST_PLAY:
                        self.paused = not self.paused

                    if event.key in [pygame.K_1, pygame.K_2, pygame.K_3, pygame.K_4, pygame.K_5, pygame.K_6]:
                        p_map = {
                            pygame.K_1: PATTERN_RUMIA_NIGHTBIRD,
                            pygame.K_2: PATTERN_CIRNO_NONSPELL,
                            pygame.K_3: PATTERN_CIRNO_FREEZE,
                            pygame.K_4: PATTERN_REMILIA_NONSPELL,
                            pygame.K_5: PATTERN_FLANDRE_NONSPELL,
                            pygame.K_6: PATTERN_FLANDRE_QED
                        }
                        self.active_pattern = p_map[event.key]
                        self.pattern_timer = 0
                        self.enemy_bullets.clear()
                        self.cirno_freeze_active = False
                        
                        # 切换弹幕强制自更新移动时序限度
                        self.boss_move_timer = 0
                        self.boss_move_active = False
                        
                        if self.game_state == ST_START:
                            self.game_state = ST_PLAY

            self.handle_input()
            self.update_physics()
            self.draw_screen()

if __name__ == "__main__":
    debugger = TouhouFPGADebugger()
    debugger.run()