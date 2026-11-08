`timescale 1ns/1ps
// Adapted from local FPGA-Touhou technical document, section 5.2.
module touhou_core(
 input wire pixel_clk, reset_n,
 input wire [9:0] scan_x, scan_y,
 input wire scan_en, scan_vs,
 input wire i_btn_up,i_btn_down,i_btn_left,i_btn_right,i_btn_start,
 output wire [11:0] vga_data_pin
);
 wire w_clk_25M=pixel_clk;
 wire w_rst_n=reset_n;
 wire [9:0] w_cur_x=scan_x, w_cur_y=scan_y;
 wire w_video_en=scan_en;
 wire vga_vs_pin=scan_vs;
 wire i_sw_shoot=1'b1, i_sw_slow=1'b0, i_sw_invincible=1'b0;
    reg r_vs_d0, r_vs_d1;
    always @(posedge w_clk_25M or negedge w_rst_n)
      if (!w_rst_n) {r_vs_d1,r_vs_d0} <= 0;
      else {r_vs_d1,r_vs_d0} <= {r_vs_d0,vga_vs_pin};
    // 暂停门控：游戏中按 R15 翻转 r_pause，屏蔽帧脉冲后所有游戏逻辑冻结。
    // VGA 时序与渲染由 w_clk_25M 持续驱动，故暂停时画面静止显示而非黑屏。
    reg r_pause;
    wire w_frame_pulse = (r_vs_d0 && !r_vs_d1) && !r_pause;

    reg r_start_d0, r_start_d1;
    always @(posedge w_clk_25M or negedge w_rst_n) begin
        if (!w_rst_n) begin
            r_start_d0 <= 1'b0;
            r_start_d1 <= 1'b0;
        end else begin
            r_start_d0 <= i_btn_start;
            r_start_d1 <= r_start_d0;
        end
    end
    wire w_start_edge = r_start_d0 && !r_start_d1;

    // ==========================================
    // 2. 游玩区与 UI 信息展示区边界定义
    // ==========================================
    wire [11:0] w_boss_hp_color;
    wire w_in_play = (w_cur_x >= 32 && w_cur_x < 416 && w_cur_y >= 16 && w_cur_y < 464);
    wire w_play_border = ((w_cur_x == 31 || w_cur_x == 416) && w_cur_y >= 15 && w_cur_y < 465) ||
                         ((w_cur_y == 15 || w_cur_y == 464) && w_cur_x >= 31 && w_cur_x < 417);
    wire w_in_ui = (w_cur_x >= 436 && w_cur_x < 620 && w_cur_y >= 16 && w_cur_y < 464);
    // UI 信息面板分区分隔线 (2px 白线, 分隔 分数/BOSS/擦弹/生命 四个区块)
    wire w_ui_divider = (w_cur_x >= 452 && w_cur_x < 604) &&
                        ((w_cur_y >= 88  && w_cur_y < 90 ) ||
                         (w_cur_y >= 136 && w_cur_y < 138) ||
                         (w_cur_y >= 184 && w_cur_y < 186));
    wire w_ui_border = ((w_cur_x == 435 || w_cur_x == 620) && w_cur_y >= 15 && w_cur_y < 465) ||
                       ((w_cur_y == 15 || w_cur_y == 464) && w_cur_x >= 435 && w_cur_x < 621) ||
                       w_ui_divider;

    localparam ST_PLAY = 2'd0, ST_GAME_OVER = 2'd1, ST_VICTORY = 2'd2, ST_START = 2'd3;
    reg [1:0] game_state;
    reg [2:0] r_lives;

    // R15 按状态复用：开始/胜负界面用于开始或重开，游戏中用于暂停/继续。
    always @(posedge w_clk_25M or negedge w_rst_n) begin
        if (!w_rst_n)
            r_pause <= 1'b0;
        else if (w_start_edge && game_state == ST_PLAY)
            r_pause <= ~r_pause;
        else if (w_start_edge && game_state != ST_PLAY)
            r_pause <= 1'b0;
        else if (game_state != ST_PLAY)
            r_pause <= 1'b0;
    end

    // ==========================================
    // 3. 动画控制与时序计数器 (周期为8帧)
    // ==========================================
    reg [4:0] r_anim_timer;
    // 帧同步与控制状态计数器，敏感列表中采用 negedge 复位触发以满足时序逻辑规范
    always @(posedge w_clk_25M or negedge w_rst_n) begin
        if (!w_rst_n) r_anim_timer <= 0;
        else if (w_start_edge && game_state != ST_PLAY) r_anim_timer <= 0;
        else if (w_frame_pulse && game_state == ST_PLAY) r_anim_timer <= r_anim_timer + 1;
    end
    wire [1:0] w_frame_idx = r_anim_timer[4:3];

    // ==========================================
    // 4. 自机与 Boss 核心运动控制
    // ==========================================
    reg [9:0] r_player_x, r_player_y;
    reg [6:0] r_inv_cnt;
    wire [3:0] w_speed = i_sw_slow ? 4'd1 : 4'd4;
    wire w_player_invincible = (r_inv_cnt > 0) || i_sw_invincible;
    wire w_hit_pulse;

    reg r_hit_flag;
    always @(posedge w_clk_25M or negedge w_rst_n) begin
        if (!w_rst_n) r_hit_flag <= 0;
        else if (w_start_edge && game_state != ST_PLAY) r_hit_flag <= 0;
        else if (w_hit_pulse) r_hit_flag <= 1;
        else if (w_frame_pulse) r_hit_flag <= 0;
    end

    reg [9:0] r_boss_hp;
    reg [2:0] r_boss_phase;
    reg signed [15:0] r_angle_step;

    localparam [9:0] BOSS_W = 10'd56;
    localparam [9:0] BOSS_H = 10'd74;
    localparam [9:0] BOSS_X_INIT = 10'd196;
    localparam [9:0] BOSS_Y_INIT = 10'd43;
    localparam [9:0] BOSS_X_MIN = 10'd80;
    localparam [9:0] BOSS_X_MAX = 10'd304;
    localparam [9:0] BOSS_Y_MIN = 10'd43;
    localparam [9:0] BOSS_Y_MAX = 10'd150;
    localparam [9:0] BOSS_X_SPEED = 10'd2;
    localparam [9:0] BOSS_Y_SPEED = 10'd1;
    localparam [7:0] BOSS_MOVE_FRAMES = 8'd45;
    localparam [7:0] BOSS_WAIT_FRAMES = 8'd240;

    reg [9:0] r_boss_x, r_boss_y;
    reg       r_boss_dir_right;
    reg       r_boss_dir_down;
    reg       r_boss_move_active;
    reg [7:0] r_boss_move_timer;
    wire w_boss_move_left  = (game_state == ST_PLAY) && r_boss_move_active && !r_boss_dir_right;
    wire w_boss_move_right = (game_state == ST_PLAY) && r_boss_move_active && r_boss_dir_right;
    wire [9:0] w_boss_center_x = r_boss_x + 10'd28;
    wire [9:0] w_boss_center_y = r_boss_y + 10'd37;

    localparam P_BULLET_NUM = 8;
    localparam P_SHOOT_PERIOD = 8;
    localparam P_BULLET_SPEED = 8;

    reg [9:0] p_bul_x[0:P_BULLET_NUM-1];
    reg [9:0] p_bul_y[0:P_BULLET_NUM-1];
    reg [P_BULLET_NUM-1:0] p_bul_act;
    reg [2:0] p_ptr;
    reg [2:0] r_p_fire_cd;

    integer j;
    integer k;

    reg [2:0] w_p_fire_slot;
    reg       w_p_fire_slot_valid;
    always @(*) begin
        w_p_fire_slot = p_ptr;
        w_p_fire_slot_valid = 1'b0;
        for (k = 0; k < P_BULLET_NUM; k = k + 1) begin
            if (!w_p_fire_slot_valid && !p_bul_act[p_ptr + k[2:0]]) begin
                w_p_fire_slot = p_ptr + k[2:0];
                w_p_fire_slot_valid = 1'b1;
            end
        end
    end

    always @(posedge w_clk_25M or negedge w_rst_n) begin
        if (!w_rst_n) begin
            r_player_x <= 208; r_player_y <= 400; r_inv_cnt <= 0;
            r_boss_hp <= 600; p_bul_act <= 0; p_ptr <= 0; r_p_fire_cd <= 0;
            r_boss_x <= BOSS_X_INIT; r_boss_y <= BOSS_Y_INIT;
            r_boss_dir_right <= 1'b1; r_boss_dir_down <= 1'b1;
            r_boss_move_active <= 1'b0; r_boss_move_timer <= BOSS_WAIT_FRAMES;
            r_boss_phase <= 3'd1; r_angle_step <= 16'sd1500;
            game_state <= ST_START; r_lives <= 3;
        end else if (w_start_edge && game_state != ST_PLAY) begin
            r_player_x <= 208; r_player_y <= 400; r_inv_cnt <= 0;
            r_boss_hp <= 600; p_bul_act <= 0; p_ptr <= 0; r_p_fire_cd <= 0;
            r_boss_x <= BOSS_X_INIT; r_boss_y <= BOSS_Y_INIT;
            r_boss_dir_right <= 1'b1; r_boss_dir_down <= 1'b1;
            r_boss_move_active <= 1'b0; r_boss_move_timer <= BOSS_WAIT_FRAMES;
            r_boss_phase <= 3'd1; r_angle_step <= 16'sd1500;
            game_state <= ST_PLAY; r_lives <= 3;
        end else if (w_frame_pulse) begin
            if (game_state == ST_PLAY) begin
                if (r_hit_flag && !w_player_invincible) begin
                    if (r_lives > 1) begin
                        r_lives <= r_lives - 1;
                        r_player_x <= 208; r_player_y <= 400; r_inv_cnt <= 120;
                    end else begin
                        r_lives <= 0;
                        game_state <= ST_GAME_OVER;
                    end
                end else begin
                    if (r_inv_cnt > 0) r_inv_cnt <= r_inv_cnt - 1;

                    if (i_btn_up && r_player_y > 16 + w_speed) r_player_y <= r_player_y - w_speed;
                    if (i_btn_down && r_player_y < 464 - 46 - w_speed) r_player_y <= r_player_y + w_speed;
                    if (i_btn_left && r_player_x > 32 + w_speed) r_player_x <= r_player_x - w_speed;
                    if (i_btn_right && r_player_x < 416 - 28 - w_speed) r_player_x <= r_player_x + w_speed;

                    if (r_boss_hp == 0) game_state <= ST_VICTORY;
                end

                // Boss 二维巡航移动: 第 1/6 阶段固定在顶端中点，其余阶段继续巡航。
                if (r_boss_hp > 0) begin
                    if (r_boss_hp > 500 || r_boss_hp <= 100) begin
                        r_boss_x <= BOSS_X_INIT;
                        r_boss_y <= BOSS_Y_INIT;
                        r_boss_move_active <= 1'b0;
                        r_boss_move_timer <= BOSS_WAIT_FRAMES;
                    end else if (r_boss_move_active) begin
                        if (r_boss_move_timer == 0) begin
                            r_boss_move_active <= 1'b0;
                            r_boss_move_timer <= BOSS_WAIT_FRAMES;
                        end else begin
                            r_boss_move_timer <= r_boss_move_timer - 1'b1;

                            if (r_boss_dir_right) begin
                                if (r_boss_x >= BOSS_X_MAX - BOSS_X_SPEED) begin
                                    r_boss_x <= BOSS_X_MAX;
                                    r_boss_dir_right <= 1'b0;
                                end else begin
                                    r_boss_x <= r_boss_x + BOSS_X_SPEED;
                                end
                            end else begin
                                if (r_boss_x <= BOSS_X_MIN + BOSS_X_SPEED) begin
                                    r_boss_x <= BOSS_X_MIN;
                                    r_boss_dir_right <= 1'b1;
                                end else begin
                                    r_boss_x <= r_boss_x - BOSS_X_SPEED;
                                end
                            end

                            if (r_boss_dir_down) begin
                                if (r_boss_y >= BOSS_Y_MAX - BOSS_Y_SPEED) begin
                                    r_boss_y <= BOSS_Y_MAX;
                                    r_boss_dir_down <= 1'b0;
                                end else begin
                                    r_boss_y <= r_boss_y + BOSS_Y_SPEED;
                                end
                            end else begin
                                if (r_boss_y <= BOSS_Y_MIN + BOSS_Y_SPEED) begin
                                    r_boss_y <= BOSS_Y_MIN;
                                    r_boss_dir_down <= 1'b1;
                                end else begin
                                    r_boss_y <= r_boss_y - BOSS_Y_SPEED;
                                end
                            end
                        end
                    end else begin
                        if (r_boss_move_timer == 0) begin
                            r_boss_move_active <= 1'b1;
                            r_boss_move_timer <= BOSS_MOVE_FRAMES;
                        end else begin
                            r_boss_move_timer <= r_boss_move_timer - 1'b1;
                        end
                    end
                end

                // 自机开火触发: 固定间隔发射，避免每帧覆盖 8 槽造成成组刷新感
                if (i_sw_shoot) begin
                    if (r_p_fire_cd == 0) begin
                        if (w_p_fire_slot_valid) begin
                            p_bul_act[w_p_fire_slot] <= 1'b1;
                            p_bul_x[w_p_fire_slot] <= r_player_x + 12;
                            p_bul_y[w_p_fire_slot] <= r_player_y;
                            p_ptr <= w_p_fire_slot + 1'b1;
                            r_p_fire_cd <= P_SHOOT_PERIOD - 1;
                        end else begin
                            r_p_fire_cd <= 0;
                        end
                    end else begin
                        r_p_fire_cd <= r_p_fire_cd - 1'b1;
                    end
                end else begin
                    r_p_fire_cd <= 0;
                end

                // 自机子弹更新
                for (j = 0; j < P_BULLET_NUM; j = j + 1) begin
                    if (p_bul_act[j]) begin
                        if (p_bul_y[j] <= 16 + P_BULLET_SPEED)
                            p_bul_act[j] <= 0;
                        else if (r_boss_hp > 0 &&
                                 p_bul_x[j] + 10'd4 > r_boss_x && p_bul_x[j] < r_boss_x + BOSS_W &&
                                 p_bul_y[j] + 10'd8 > r_boss_y + 10'd17 && p_bul_y[j] < r_boss_y + BOSS_H) begin
                            p_bul_act[j] <= 0;
                            r_boss_hp <= r_boss_hp - 1;
                        end else begin
                            p_bul_y[j] <= p_bul_y[j] - P_BULLET_SPEED;
                        end
                    end
                end

                // Boss 六阶段弹幕控制器: 每 100 HP 切换一种弹幕形态
                if (r_boss_hp > 500) begin
                    r_boss_phase <= 3'd1; r_angle_step <= 16'sd1100;
                end else if (r_boss_hp > 400) begin
                    r_boss_phase <= 3'd2; r_angle_step <= -16'sd1500;
                end else if (r_boss_hp > 300) begin
                    r_boss_phase <= 3'd3; r_angle_step <= 16'sd2100;
                end else if (r_boss_hp > 200) begin
                    r_boss_phase <= 3'd4; r_angle_step <= -16'sd358;
                end else if (r_boss_hp > 100) begin
                    r_boss_phase <= 3'd5; r_angle_step <= 16'sd3400;
                end else if (r_boss_hp > 0) begin
                    r_boss_phase <= 3'd6; r_angle_step <= -16'sd4100;
                end
            end
        end
    end

    // ==========================================
    // 5. 自机 ROM 寻址与防溢出保护 (28x46 大小)
    // ==========================================
    wire signed [15:0] s_dx = $signed({6'b0, w_cur_x}) - $signed({6'b0, r_player_x});
    wire signed [15:0] s_dy = $signed({6'b0, w_cur_y}) - $signed({6'b0, r_player_y});

    wire [4:0] dx = (s_dx >= 0 && s_dx < 28) ? s_dx[4:0] : 5'd0;
    wire [5:0] dy = (s_dy >= 0 && s_dy < 46) ? s_dy[5:0] : 6'd0;

    reg [6:0] r_p_x_sheet;
    reg [6:0] r_p_y_sheet;
    reg [13:0] r_rom_addr;
    wire [11:0] w_player_pixel;

    always @(*) begin
        if (i_btn_left) begin
            r_p_x_sheet = (w_frame_idx * 28) + dx;
            r_p_y_sheet = 46 + dy;
        end else if (i_btn_right) begin
            r_p_x_sheet = (w_frame_idx * 28) + (27 - dx);
            r_p_y_sheet = 46 + dy;
        end else begin
            r_p_x_sheet = (w_frame_idx * 28) + dx;
            r_p_y_sheet = dy;
        end
    end

    always @(posedge w_clk_25M) begin
        r_rom_addr <= {7'b0, r_p_x_sheet} + ({7'b0, r_p_y_sheet} * 14'd112);
    end

    // 显式将写入端口拉低，防止 Block RAM 产生黑盒悬空引脚告警
    player_rom u_reimu (
        .clka(w_clk_25M),
        .addra(r_rom_addr),
        .douta(w_player_pixel)
    );

    // ==========================================
    // 5.1 自机子弹 (玩家子弹) 组合逻辑
    // ==========================================
    reg w_pbul_draw;
    reg [9:0] pdx, pdy;
    always @(*) begin
        w_pbul_draw = 0;
        for (j = 0; j < P_BULLET_NUM; j = j + 1) begin
            pdx = w_cur_x - p_bul_x[j]; pdy = w_cur_y - p_bul_y[j];
            if (p_bul_act[j] && pdx < 4 && pdy < 8) w_pbul_draw = 1; // 4x8 短弹, 固定发射间隔形成均匀弹列
        end
    end

    // ==========================================
    // 6. Boss ROM 寻址与实例映射 (56x74 大小)
    // ==========================================
    wire signed [15:0] s_bdx = $signed({6'b0, w_cur_x}) - $signed({6'b0, r_boss_x});
    wire signed [15:0] s_bdy = $signed({6'b0, w_cur_y}) - $signed({6'b0, r_boss_y});

    wire [5:0] bdx = (s_bdx >= 0 && s_bdx < 56) ? s_bdx[5:0] : 6'd0;
    wire [6:0] bdy = (s_bdy >= 0 && s_bdy < 74) ? s_bdy[6:0] : 7'd0;

    reg [8:0] r_boss_x_sheet;
    reg [14:0] r_boss_rom_addr;
    wire [11:0] w_boss_pixel;

    // 根据 Boss 移动标志选择对应的动作帧与镜像映射地址
    always @(*) begin
        if (w_boss_move_right) begin
            r_boss_x_sheet = 9'd224 + {3'b0, bdx};
        end else if (w_boss_move_left) begin
            r_boss_x_sheet = 9'd224 + {3'b0, (6'd55 - bdx)};
        end else begin
            r_boss_x_sheet = ({7'b0, w_frame_idx} * 9'd56) + {3'b0, bdx};
        end
    end

    // Y * 280 = Y * (256 + 16 + 8) = (Y<<8) + (Y<<4) + (Y<<3)
    always @(posedge w_clk_25M) begin
        r_boss_rom_addr <= {6'b0, r_boss_x_sheet} + ({8'b0, bdy} * 15'd280);
    end

    boss_rom u_boss (
        .clka(w_clk_25M),
        .addra(r_boss_rom_addr),
        .douta(w_boss_pixel)
    );

    // ==========================================
    // 6.1 滚动背景控制逻辑 (256x256 大小)
    // ==========================================
    // 计数器扩展至 10 位，完整覆盖 768 周期寻址，解决 9 位溢出导致背景断续跳变的问题
    reg [9:0] r_bg_scroll_y;
    always @(posedge w_clk_25M or negedge w_rst_n) begin
        if (!w_rst_n) begin
            r_bg_scroll_y <= 10'd0;
        end else if (w_start_edge && game_state != ST_PLAY) begin
            r_bg_scroll_y <= 10'd0;
        end else if (w_frame_pulse && game_state == ST_PLAY) begin
            if (r_bg_scroll_y == 10'd767)
                r_bg_scroll_y <= 10'd0;
            else
                r_bg_scroll_y <= r_bg_scroll_y + 1'b1;
        end
    end

    // 采用减法产生下行滚动的视觉移动效果
    wire [9:0] play_y_offset = (w_cur_y >= 16) ? (w_cur_y - 16) : 10'd0;
    wire [9:0] offset_y = (r_bg_scroll_y == 10'd0) ? 10'd0 : (10'd768 - r_bg_scroll_y);
    wire [10:0] bg_y_world_raw = play_y_offset + offset_y;

    // 无除法求模器结构，采用极低时延的减法逻辑实现周期回绕
    wire [9:0] bg_y_world = (bg_y_world_raw >= 11'd768) ? (bg_y_world_raw - 11'd768) : bg_y_world_raw[9:0];
    wire [7:0] bg_y = bg_y_world[7:0];

    // 三层垂直行判定 (每层高度 256)
    wire [1:0] block_row = (bg_y_world < 10'd256) ? 2'd0 : (bg_y_world < 10'd512) ? 2'd1 : 2'd2;

    wire [9:0] x_rel = (w_cur_x >= 32) ? (w_cur_x - 32) : 10'd0;

    reg [7:0] r_bg_x;
    reg r_bg_black;

    // 背景平铺与缝合选择，通过垂直块序号选择相应的水平寻址逻辑，并对边界进行溢出保护
    always @(*) begin
        r_bg_black = 0;
        r_bg_x = 0;
        if (block_row == 2'd0) begin
            if (x_rel >= 128) begin
                r_bg_x = x_rel[7:0] - 8'd128;
            end else begin
                r_bg_black = 1;
            end
        end else if (block_row == 2'd1) begin
            if (x_rel < 256) begin
                r_bg_x = 8'd255 - x_rel[7:0];
            end else begin
                r_bg_x = x_rel[7:0];
            end
        end else begin
            if (x_rel < 192) begin
                r_bg_x = x_rel[7:0] + 8'd64;
            end else begin
                r_bg_x = 8'd191 - x_rel[7:0];
            end
        end
    end

    reg [15:0] r_bg_rom_addr;
    always @(posedge w_clk_25M) begin
        r_bg_rom_addr <= {bg_y, r_bg_x};
    end

    wire [3:0] w_bg_pixel_index;
    background_rom u_bg (
        .clka(w_clk_25M),
        .addra(r_bg_rom_addr),
        .douta(w_bg_pixel_index)
    );

    // ==========================================
    // 6.2 16 色硬件调色板译码器
    // ==========================================
    reg [3:0]  r_bg_pixel_index_d1; // 暂存 1 拍背景显存索引值，用于流水线对齐控制
    reg [11:0] w_bg_pixel_rgb;

    always @(*) begin
        case (r_bg_pixel_index_d1)
            4'h0: w_bg_pixel_rgb = 12'h121;
            4'h1: w_bg_pixel_rgb = 12'h521;
            4'h2: w_bg_pixel_rgb = 12'h910;
            4'h3: w_bg_pixel_rgb = 12'ha52;
            4'h4: w_bg_pixel_rgb = 12'h542;
            4'h5: w_bg_pixel_rgb = 12'hb74;
            4'h6: w_bg_pixel_rgb = 12'h554;
            4'h7: w_bg_pixel_rgb = 12'hb84;
            4'h8: w_bg_pixel_rgb = 12'h353;
            4'h9: w_bg_pixel_rgb = 12'h000;
            4'ha: w_bg_pixel_rgb = 12'h010;
            4'hb: w_bg_pixel_rgb = 12'h200;
            4'hc: w_bg_pixel_rgb = 12'h500;
            4'hd: w_bg_pixel_rgb = 12'h600;
            4'he: w_bg_pixel_rgb = 12'h800;
            4'hf: w_bg_pixel_rgb = 12'h210;
            default: w_bg_pixel_rgb = 12'h000;
        endcase
    end

    // ==========================================
    // 7. CORDIC 模块与 GPU 弹幕引擎集成
    // ==========================================
    reg signed [15:0] r_fire_angle;
    wire signed [15:0] w_sin, w_cos;

    // CORDIC(Radians) 输入相位有效范围仅 [-π, π]，IP 不会自动折叠超范围的角度。
    // π 在 16 位、13 位小数的定点格式下约为 25736，2π 约为 51472。
    // 每帧累加后必须把相位折叠回 [-π, π]，否则 CORDIC 会输出错误的 sin/cos，
    // 导致各阶段弹幕方向全部糊在一起、看不出区别。
    localparam signed [17:0] PI_Q13  = 18'sd25736;   //  π
    localparam signed [17:0] PI2_Q13 = 18'sd51472;   //  2π
    wire signed [17:0] w_angle_sum  = $signed(r_fire_angle) + $signed(r_angle_step);
    wire signed [17:0] w_angle_wrap = (w_angle_sum >  PI_Q13) ? (w_angle_sum - PI2_Q13) :
                                      (w_angle_sum < -PI_Q13) ? (w_angle_sum + PI2_Q13) :
                                                                 w_angle_sum;
    always @(posedge w_clk_25M or negedge w_rst_n) begin
        if (!w_rst_n)
            r_fire_angle <= 16'sd0;
        else if (w_start_edge && game_state != ST_PLAY)
            r_fire_angle <= 16'sd0;
        else if (w_frame_pulse && game_state == ST_PLAY)
            r_fire_angle <= w_angle_wrap[15:0];
    end

    angle_lut u_math (.aclk(w_clk_25M), .s_axis_phase_tvalid(1'b1), .s_axis_phase_tdata(r_fire_angle), .m_axis_dout_tdata({w_sin, w_cos}));

    // 弹幕节奏已移入 gpu_bullet_manager：这里保持游戏中持续使能，
    // 模块内部按 60Hz pattern_timer 发射。
    wire w_fire_en = (r_boss_hp > 0) && (game_state == ST_PLAY);
    wire w_ebul_draw, w_ebul_frozen, w_graze_pulse;

    gpu_bullet_manager #(.N_BULLETS(64)) u_gpu_ebul (
        .i_clk_25M(w_clk_25M),
        .i_rst_n(w_rst_n),
        .i_clear(w_start_edge && game_state != ST_PLAY),
        .i_frame_pulse(w_frame_pulse), .i_cur_x(w_cur_x), .i_cur_y(w_cur_y),
        .i_player_x(r_player_x), .i_player_y(r_player_y), .i_player_inv(w_player_invincible),
        .i_fire_en(w_fire_en), .i_pattern_phase(r_boss_phase), .i_boss_x(w_boss_center_x), .i_boss_y(w_boss_center_y),
        .i_vx_raw(w_cos), .i_vy_raw(w_sin),
        .o_bullet_draw(w_ebul_draw), .o_bullet_frozen(w_ebul_frozen), .o_hit_event(w_hit_pulse), .o_graze_event(w_graze_pulse)
    );

    // ==========================================
    // 8. 全幅 8位对8位 BCD 加减分数系统
    // ==========================================
    reg [31:0] r_score_bcd;
    reg [31:0] r_graze_bcd;

    function [31:0] bcd_add_8_full(input[31:0] val1, input[31:0] val2);
        reg [4:0] s0, s1, s2, s3, s4, s5, s6, s7;
        reg c0, c1, c2, c3, c4, c5, c6, c7;
        begin
            s0 = val1[3:0]   + val2[3:0];   c0 = (s0 > 9); bcd_add_8_full[3:0]   = c0 ? s0 - 10 : s0;
            s1 = val1[7:4]   + val2[7:4]   + c0; c1 = (s1 > 9); bcd_add_8_full[7:4]   = c1 ? s1 - 10 : s1;
            s2 = val1[11:8]  + val2[11:8]  + c1; c2 = (s2 > 9); bcd_add_8_full[11:8]  = c2 ? s2 - 10 : s2;
            s3 = val1[15:12] + val2[15:12] + c2; c3 = (s3 > 9); bcd_add_8_full[15:12] = c3 ? s3 - 10 : s3;
            s4 = val1[19:16] + val2[19:16] + c3; c4 = (s4 > 9); bcd_add_8_full[19:16] = c4 ? s4 - 10 : s4;
            s5 = val1[23:20] + val2[23:20] + c4; c5 = (s5 > 9); bcd_add_8_full[23:20] = c5 ? s5 - 10 : s5;
            s6 = val1[27:24] + val2[27:24] + c5; c6 = (s6 > 9); bcd_add_8_full[27:24] = c6 ? s6 - 10 : s6;
            s7 = val1[31:28] + val2[31:28] + c6; bcd_add_8_full[31:28] = (s7 > 9) ? s7 - 10 : s7;
        end
    endfunction

    function [31:0] bcd_sub_1000(input[31:0] val);
        begin
            if (val[15:12] > 0) val[15:12] = val[15:12] - 1;
            else if (val[19:16] > 0) begin val[19:16] = val[19:16] - 1; val[15:12] = 9; end
            else if (val[23:20] > 0) begin val[23:20] = val[23:20] - 1; val[19:16] = 9; val[15:12] = 9; end
            else if (val[27:24] > 0) begin val[27:24] = val[27:24] - 1; val[23:20] = 9; val[19:16] = 9; val[15:12] = 9; end
            else val = 0;
            bcd_sub_1000 = val;
        end
    endfunction

    // 擦弹大额加分控制逻辑（500分）
    reg [31:0] r_add_score;
    always @(*) begin
        if (game_state != ST_PLAY) r_add_score = 32'h00000000;
        else if (w_graze_pulse) r_add_score = 32'h00000500;
        else if (r_boss_hp > 0) r_add_score = 32'h00000001;
        else r_add_score = 32'h00000000;
    end

    always @(posedge w_clk_25M or negedge w_rst_n) begin
        if (!w_rst_n) begin
            r_score_bcd <= 0;
            r_graze_bcd <= 0;
        end else if (w_start_edge && game_state != ST_PLAY) begin
            r_score_bcd <= 0;
            r_graze_bcd <= 0;
        end else if (w_frame_pulse) begin
            if (game_state == ST_PLAY) begin
                if (r_hit_flag && !w_player_invincible) r_score_bcd <= bcd_sub_1000(r_score_bcd);
                else r_score_bcd <= bcd_add_8_full(r_score_bcd, r_add_score);

                if (w_graze_pulse) r_graze_bcd <= bcd_add_8_full(r_graze_bcd, 32'h00000001);
            end
        end
    end



    // ==========================================
    // 9. UI 文字与色块渲染 (物理字模区域)
    // ==========================================
    reg [14:0] font_rom [0:31];
    initial begin
        font_rom[0] = 15'b111_101_101_101_111; font_rom[1] = 15'b010_010_010_010_010;
        font_rom[2] = 15'b111_001_111_100_111; font_rom[3] = 15'b111_001_111_001_111;
        font_rom[4] = 15'b101_101_111_001_001; font_rom[5] = 15'b111_100_111_001_111;
        font_rom[6] = 15'b111_100_111_101_111; font_rom[7] = 15'b111_001_010_010_010;
        font_rom[8] = 15'b111_101_111_101_111; font_rom[9] = 15'b111_101_111_001_111;
        font_rom[10]= 15'b111_101_111_101_101; font_rom[11]= 15'b111_100_111_100_111; // A, E
        font_rom[12]= 15'b111_100_101_101_111; font_rom[13]= 15'b111_111_101_101_101; // G, M
        font_rom[14]= 15'b111_101_101_101_111; font_rom[15]= 15'b111_101_110_101_101; // O, R
        font_rom[16]= 15'b101_101_101_101_010; font_rom[17]= 15'b101_101_111_010_010; // V, Y
        font_rom[18]= 15'b101_101_101_101_111; font_rom[19]= 15'b101_101_101_111_101; // U, W
        font_rom[20]= 15'b111_010_010_010_111; font_rom[21]= 15'b101_111_111_101_101; // I, N
        font_rom[22]= 15'b100_100_100_100_111; font_rom[23]= 15'b111_100_110_100_100; // L, F
        font_rom[24]= 15'b000_000_000_000_000; font_rom[25]= 15'b000_010_000_010_000; // space, :
        font_rom[26]= 15'b111_001_010_100_111; // Z (3x5 倾角对齐字模)
        font_rom[27]= 15'b110_101_110_101_110; font_rom[28]= 15'b111_100_111_001_111; // B, S
        font_rom[29]= 15'b111_101_111_100_100; // P
        font_rom[30]= 15'b111_010_010_010_010; // T
        font_rom[31]=0;
    end

    // BOSS 血量二进制(0~600) -> 十进制百/十/个位 (供 UI 显示, 综合器优化常数除法)
    wire [3:0] hp_h = r_boss_hp / 100;
    wire [3:0] hp_t = (r_boss_hp / 10) % 10;
    wire [3:0] hp_o = r_boss_hp % 10;

    // 1. 分数 UI 区块 (Y:56~75)
    wire w_in_score_area = (w_cur_x >= 464 && w_cur_x < 592 && w_cur_y >= 56 && w_cur_y < 76);
    wire [3:0] ui_digit_idx = (w_cur_x - 464) >> 4;
    wire [3:0] ui_pixel_x   = ((w_cur_x - 464) & 15) >> 2;
    wire [3:0] ui_pixel_y   = (w_cur_y - 56) >> 2;
    reg [4:0] cur_ui_val;
    always @(*) begin
        case(ui_digit_idx)
            0: cur_ui_val = r_score_bcd[31:28]; 1: cur_ui_val = r_score_bcd[27:24];
            2: cur_ui_val = r_score_bcd[23:20]; 3: cur_ui_val = r_score_bcd[19:16];
            4: cur_ui_val = r_score_bcd[15:12]; 5: cur_ui_val = r_score_bcd[11:8];
            6: cur_ui_val = r_score_bcd[7:4];   7: cur_ui_val = r_score_bcd[3:0];
            default: cur_ui_val = 24;
        endcase
    end

    // 2. BOSS 血量 UI 区块 (Y:104~123)  "BOSS:XXX"
    wire w_in_boss_area = (w_cur_x >= 464 && w_cur_x < 592 && w_cur_y >= 104 && w_cur_y < 124);
    wire [3:0] boss_digit_idx = (w_cur_x - 464) >> 4;
    wire [3:0] boss_pixel_x   = ((w_cur_x - 464) & 15) >> 2;
    wire [3:0] boss_pixel_y   = (w_cur_y - 104) >> 2;
    reg [4:0] cur_boss_val;
    always @(*) begin
        case(boss_digit_idx)
            0: cur_boss_val = 27; // B
            1: cur_boss_val = 14; // O
            2: cur_boss_val = 28; // S
            3: cur_boss_val = 28; // S
            4: cur_boss_val = 25; // :
            5: cur_boss_val = {1'b0, hp_h};
            6: cur_boss_val = {1'b0, hp_t};
            7: cur_boss_val = {1'b0, hp_o};
            default: cur_boss_val = 24;
        endcase
    end

    // 3. 擦弹 UI 区块 (Y:152~171)
    wire w_in_graze_area = (w_cur_x >= 464 && w_cur_x < 608 && w_cur_y >= 152 && w_cur_y < 172);
    wire [3:0] graze_digit_idx = (w_cur_x - 464) >> 4;
    wire [3:0] graze_pixel_x   = ((w_cur_x - 464) & 15) >> 2;
    wire [3:0] graze_pixel_y   = (w_cur_y - 152) >> 2;
    reg [4:0] cur_graze_val;
    always @(*) begin
        case(graze_digit_idx)
            0: cur_graze_val = 12; // G
            1: cur_graze_val = 15; // R
            2: cur_graze_val = 10; // A
            3: cur_graze_val = 26; // Z
            4: cur_graze_val = 11; // E
            5: cur_graze_val = 25; // :
            6: cur_graze_val = {1'b0, r_graze_bcd[11:8]};
            7: cur_graze_val = {1'b0, r_graze_bcd[7:4]};
            8: cur_graze_val = {1'b0, r_graze_bcd[3:0]};
            default: cur_graze_val = 24;
        endcase
    end

    // 4. 生命值 UI 区块 (Y:200~219)
    wire w_in_life_area = (w_cur_x >= 464 && w_cur_x < 576 && w_cur_y >= 200 && w_cur_y < 220);
    wire [3:0] life_digit_idx = (w_cur_x - 464) >> 4;
    wire [3:0] life_pixel_x   = ((w_cur_x - 464) & 15) >> 2;
    wire [3:0] life_pixel_y   = (w_cur_y - 200) >> 2;
    reg [4:0] cur_life_val;
    always @(*) begin
        case(life_digit_idx)
            0: cur_life_val = 22; // L
            1: cur_life_val = 20; // I
            2: cur_life_val = 23; // F
            3: cur_life_val = 11; // E
            4: cur_life_val = 25; // :
            5: cur_life_val = 24; // space
            6: cur_life_val = {2'b00, r_lives};
            default: cur_life_val = 24;
        endcase
    end

    // 4. 屏幕中央消息提示
    wire w_in_msg_area = (w_cur_x >= 152 && w_cur_x < 296 && w_cur_y >= 220 && w_cur_y < 240);
    wire [3:0] msg_digit_idx = (w_cur_x - 152) >> 4;
    wire [3:0] msg_pixel_x   = ((w_cur_x - 152) & 15) >> 2;
    wire [3:0] msg_pixel_y   = (w_cur_y - 220) >> 2;
    reg [4:0] cur_msg_val;
    always @(*) begin
        if (game_state == ST_GAME_OVER) begin
            case(msg_digit_idx)
                0: cur_msg_val = 12; 1: cur_msg_val = 10; 2: cur_msg_val = 13; 3: cur_msg_val = 11; // GAME
                4: cur_msg_val = 24; // space
                5: cur_msg_val = 14; 6: cur_msg_val = 16; 7: cur_msg_val = 11; 8: cur_msg_val = 15; // OVER
                default: cur_msg_val = 24;
            endcase
        end else if (game_state == ST_VICTORY) begin
            case(msg_digit_idx)
                0: cur_msg_val = 24; 1: cur_msg_val = 17; 2: cur_msg_val = 14; 3: cur_msg_val = 18; // YOU
                4: cur_msg_val = 24; // space
                5: cur_msg_val = 19; 6: cur_msg_val = 20; 7: cur_msg_val = 21; 8: cur_msg_val = 24; // WIN
                default: cur_msg_val = 24;
            endcase
        end else if (game_state == ST_START) begin
            case(msg_digit_idx)
                2: cur_msg_val = 28; // S
                3: cur_msg_val = 30; // T
                4: cur_msg_val = 10; // A
                5: cur_msg_val = 15; // R
                6: cur_msg_val = 30; // T
                default: cur_msg_val = 24;
            endcase
        end else if (r_pause) begin
            case(msg_digit_idx)
                2: cur_msg_val = 29; // P
                3: cur_msg_val = 10; // A
                4: cur_msg_val = 18; // U
                5: cur_msg_val = 28; // S
                6: cur_msg_val = 11; // E
                default: cur_msg_val = 24;
            endcase
        end else cur_msg_val = 24;
    end

    wire [14:0] fbits_ui = font_rom[cur_ui_val], fbits_life = font_rom[cur_life_val], fbits_msg = font_rom[cur_msg_val], fbits_graze = font_rom[cur_graze_val], fbits_boss = font_rom[cur_boss_val];
    wire [1:0] safe_ui_px = (ui_pixel_x < 3) ? (2 - ui_pixel_x[1:0]) : 2'd0;
    wire [1:0] safe_life_px = (life_pixel_x < 3) ? (2 - life_pixel_x[1:0]) : 2'd0;
    wire [1:0] safe_msg_px = (msg_pixel_x < 3) ? (2 - msg_pixel_x[1:0]) : 2'd0;
    wire [1:0] safe_graze_px = (graze_pixel_x < 3) ? (2 - graze_pixel_x[1:0]) : 2'd0;
    wire [1:0] safe_boss_px = (boss_pixel_x < 3) ? (2 - boss_pixel_x[1:0]) : 2'd0;

    wire w_ui_font_on = w_in_score_area && (ui_pixel_x < 3) && fbits_ui[(4 - ui_pixel_y)*3 + safe_ui_px];
    wire w_life_font_on = w_in_life_area && (life_pixel_x < 3) && fbits_life[(4 - life_pixel_y)*3 + safe_life_px];
    wire w_msg_font_on = w_in_msg_area && (game_state != ST_PLAY || r_pause) && (msg_pixel_x < 3) && fbits_msg[(4 - msg_pixel_y)*3 + safe_msg_px];
    wire w_graze_font_on = w_in_graze_area && (graze_pixel_x < 3) && fbits_graze[(4 - graze_pixel_y)*3 + safe_graze_px];
    wire w_boss_font_on = w_in_boss_area && (boss_pixel_x < 3) && fbits_boss[(4 - boss_pixel_y)*3 + safe_boss_px];

    wire w_font_on = w_ui_font_on || w_life_font_on || w_msg_font_on || w_graze_font_on || w_boss_font_on;

    wire [11:0] w_font_color = (w_msg_font_on && game_state == ST_GAME_OVER) ? 12'hF00 :
                               (w_msg_font_on && game_state == ST_VICTORY) ? 12'h0F0 :
                               (w_msg_font_on && r_pause) ? 12'h0FF :  // PAUSE 青色
                               (w_boss_font_on) ? (r_boss_hp == 0 ? 12'hF00 : w_boss_hp_color) : // BOSS 血量随阶段变色; 归零时仍显示红色 BOSS:0
                               12'hFF0;

    // ==========================================
    // 10. Boss 阶段血条与独立阶段色
    // ==========================================
    assign w_boss_hp_color = (r_boss_hp > 500) ? 12'h0F0 :
                                  (r_boss_hp > 400) ? 12'h4F8 :
                                  (r_boss_hp > 300) ? 12'h0FF :
                                  (r_boss_hp > 200) ? 12'hFF0 :
                                  (r_boss_hp > 100) ? 12'hF80 :
                                  (r_boss_hp > 0)   ? 12'hF00 : 12'h000;

    wire w_is_boss_hp = (w_cur_y >= 16 && w_cur_y <= 20) && (w_cur_x >= (224 - (r_boss_hp>>2))) && (w_cur_x <= (224 + (r_boss_hp>>2)));
    wire w_is_boss_bd = (w_cur_x >= r_boss_x && w_cur_x < r_boss_x + BOSS_W &&
                         w_cur_y >= r_boss_y && w_cur_y < r_boss_y + BOSS_H) && (r_boss_hp > 0);
    wire w_player_visible = (r_inv_cnt == 0) ? 1'b1 : r_inv_cnt[3];

    // ==========================================
    // 11. 四阶（_d4）完全深度延迟对齐机制
    // ==========================================
    reg r_p_area_d1, r_p_area_d2, r_p_area_d3, r_p_area_d4;
    reg r_v_en_d1, r_v_en_d2, r_v_en_d3, r_v_en_d4;
    reg r_in_play_d1, r_in_play_d2, r_in_play_d3, r_in_play_d4;
    reg r_border_d1, r_border_d2, r_border_d3, r_border_d4;
    reg r_in_ui_d1, r_in_ui_d2, r_in_ui_d3, r_in_ui_d4;
    reg r_ui_border_d1, r_ui_border_d2, r_ui_border_d3, r_ui_border_d4;
    reg r_font_on_d1, r_font_on_d2, r_font_on_d3, r_font_on_d4;
    reg r_is_boss_hp_d1, r_is_boss_hp_d2, r_is_boss_hp_d3, r_is_boss_hp_d4;
    reg r_is_boss_bd_d1, r_is_boss_bd_d2, r_is_boss_bd_d3, r_is_boss_bd_d4;
    reg r_pbul_draw_d1, r_pbul_draw_d2, r_pbul_draw_d3, r_pbul_draw_d4;
    reg r_ebul_draw_d1, r_ebul_draw_d2, r_ebul_draw_d3;
    reg r_ebul_frozen_d1, r_ebul_frozen_d2, r_ebul_frozen_d3; // 冻结态标记, 与 ebul_draw 同步延迟
    reg r_player_visible_d1, r_player_visible_d2, r_player_visible_d3, r_player_visible_d4;
    reg [11:0] r_boss_hp_color_d1, r_boss_hp_color_d2, r_boss_hp_color_d3, r_boss_hp_color_d4;
    reg [11:0] r_font_color_d1, r_font_color_d2, r_font_color_d3, r_font_color_d4;

    // 背景控制流水对齐通道
    reg [11:0] r_bg_pixel_d1;
    reg r_bg_black_d1, r_bg_black_d2, r_bg_black_d3, r_bg_black_d4;

    always @(posedge w_clk_25M) begin
        // 延迟一级 (_d1)
        r_p_area_d1      <= (w_cur_x >= r_player_x && w_cur_x < r_player_x + 28 && w_cur_y >= r_player_y && w_cur_y < r_player_y + 46);
        r_v_en_d1        <= w_video_en;
        r_in_play_d1     <= w_in_play;
        r_border_d1      <= w_play_border;
        r_in_ui_d1       <= w_in_ui;
        r_ui_border_d1   <= w_ui_border;
        r_font_on_d1     <= w_font_on;
        r_is_boss_hp_d1  <= w_is_boss_hp;
        r_is_boss_bd_d1  <= w_is_boss_bd;
        r_pbul_draw_d1   <= w_pbul_draw;
        r_ebul_draw_d1   <= w_ebul_draw;
        r_ebul_frozen_d1 <= w_ebul_frozen;
        r_player_visible_d1 <= w_player_visible;
        r_boss_hp_color_d1  <= w_boss_hp_color;
        r_font_color_d1     <= w_font_color;

        r_bg_pixel_index_d1 <= w_bg_pixel_index; // 暂存 1 拍背景显存索引值，用于流水线对齐控制
        r_bg_black_d1       <= r_bg_black;

        // 延迟二级 (_d2)
        r_p_area_d2      <= r_p_area_d1;
        r_v_en_d2        <= r_v_en_d1;
        r_in_play_d2     <= r_in_play_d1;
        r_border_d2      <= r_border_d1;
        r_in_ui_d2       <= r_in_ui_d1;
        r_ui_border_d2   <= r_ui_border_d1;
        r_font_on_d2     <= r_font_on_d1;
        r_is_boss_hp_d2  <= r_is_boss_hp_d1;
        r_is_boss_bd_d2  <= r_is_boss_bd_d1;
        r_pbul_draw_d2   <= r_pbul_draw_d1;
        r_ebul_draw_d2   <= r_ebul_draw_d1; // 背景显存延迟对齐通路
        r_ebul_frozen_d2 <= r_ebul_frozen_d1;
        r_player_visible_d2 <= r_player_visible_d1;
        r_boss_hp_color_d2  <= r_boss_hp_color_d1;
        r_font_color_d2     <= r_font_color_d1;
        r_bg_black_d2       <= r_bg_black_d1;

        // 延迟三级 (_d3)
        r_p_area_d3      <= r_p_area_d2;
        r_v_en_d3        <= r_v_en_d2;
        r_in_play_d3     <= r_in_play_d2;
        r_border_d3      <= r_border_d2;
        r_in_ui_d3       <= r_in_ui_d2;
        r_ui_border_d3   <= r_ui_border_d2;
        r_font_on_d3     <= r_font_on_d2;
        r_is_boss_hp_d3  <= r_is_boss_hp_d2;
        r_is_boss_bd_d3  <= r_is_boss_bd_d2;
        r_pbul_draw_d3   <= r_pbul_draw_d2;
        r_ebul_draw_d3   <= r_ebul_draw_d2;
        r_ebul_frozen_d3 <= r_ebul_frozen_d2;
        r_player_visible_d3 <= r_player_visible_d2;
        r_boss_hp_color_d3  <= r_boss_hp_color_d2;
        r_font_color_d3     <= r_font_color_d2;
        r_bg_black_d3       <= r_bg_black_d2;

        // 延迟四级 (_d4)
        r_p_area_d4      <= r_p_area_d3;
        r_v_en_d4        <= r_v_en_d3;
        r_in_play_d4     <= r_in_play_d3;
        r_border_d4      <= r_border_d3;
        r_in_ui_d4       <= r_in_ui_d3;
        r_ui_border_d4   <= r_ui_border_d3;
        r_font_on_d4     <= r_font_on_d3;
        r_is_boss_hp_d4  <= r_is_boss_hp_d3;
        r_is_boss_bd_d4  <= r_is_boss_bd_d3;
        r_pbul_draw_d4   <= r_pbul_draw_d3;
        r_player_visible_d4 <= r_player_visible_d3;
        r_boss_hp_color_d4  <= r_boss_hp_color_d3;
        r_font_color_d4     <= r_font_color_d3;
        r_bg_black_d4       <= r_bg_black_d3;
    end

    // 结合裁剪使能信号进行多路混合，未裁剪区域输出调色板译码后的 12 位 RGB 真彩色
    wire [11:0] w_bg_final_pixel = (r_bg_black_d4) ? 12'h000 : w_bg_pixel_rgb;

    // 优先级混色输出
    assign vga_data_pin =
        (!r_v_en_d4) ? 12'h000 :
        (r_border_d4 || r_ui_border_d4) ? 12'hFFF :
        (r_font_on_d4) ? r_font_color_d4 :
        (r_in_ui_d4) ? 12'h112 :
        (!r_in_play_d4) ? 12'h000 :
        (r_is_boss_hp_d4) ? r_boss_hp_color_d4 : // 渲染管线末端混合，血条应用独立阶段色
        (r_p_area_d4 && w_player_pixel != 12'hf0f && r_player_visible_d4) ? w_player_pixel :
        (r_pbul_draw_d4) ? 12'h0FF :
        (r_is_boss_bd_d4 && w_boss_pixel != 12'hf0f) ? w_boss_pixel : // Boss 本体应用原始 ROM 纹理色
        (r_ebul_draw_d3) ? (r_ebul_frozen_d3 ? 12'hFFF : 12'hFF0) : // 冻结态白色, 其余黄色
        w_bg_final_pixel;

    // ==========================================

endmodule
