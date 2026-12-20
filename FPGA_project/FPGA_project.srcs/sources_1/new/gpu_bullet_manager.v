// From local FPGA-Touhou technical document, section 5.1.
`timescale 1ns / 1ps

module gpu_bullet_manager #(
    parameter N_BULLETS = 256,
    // Acceleration is in the same Q13 units as velocity, per frame.
    parameter signed [17:0] ACCEL_X = 0,
    parameter signed [17:0] ACCEL_Y = 0,
    parameter [7:0] ACCEL_FRAMES = 0
)(
    input            i_clk_25M,     // 统一的 25.175MHz 像素时钟
    input            i_rst_n,
    input            i_clear,       // 新一局开始时清空子弹状态与 VRAM
    input            i_frame_pulse, // 60Hz 帧同步脉冲

    // 渲染坐标输入
    input      [9:0] i_cur_x, i_cur_y,
    // 玩家坐标与无敌状态
    input      [9:0] i_player_x, i_player_y,
    input      [6:0] i_player_fx, i_player_fy,
    input            i_player_inv,

    // 弹幕控制输入
    input            i_fire_en,      // 游戏中/Boss 存活时保持为 1，弹幕节奏由本模块内部计时
    input      [2:0] i_pattern_phase,
    input      [9:0] i_boss_x, i_boss_y,
    input signed [15:0] i_vx_raw, i_vy_raw,
    input [5:0] i_card2_scatter_valid,
    input [119:0] i_card2_scatter_x, i_card2_scatter_y,
    input [11:0] i_card2_scatter_side,
    output wire signed [16:0] o_aim_x, o_aim_y,

    // 引擎输出
    output           o_bullet_draw,
    output           o_bullet_frozen, // 当前像素属于冻结态子弹 (阶段3), 顶层据此上白色
    output reg       o_hit_event,
    output           o_render_idle,
    output           o_stamp_valid,
    output     [8:0] o_stamp_x, o_stamp_y,
    output           o_stamp_highlight,
    output [2:0]     o_stamp_shade,
    output reg       o_graze_event
);

    // ==========================================
    // The shared renderer clears its back buffer before requesting a frame.
    // No erase pass or writes to the live scan buffer.
    localparam S_IDLE=0, S_SPAWN=1, S_UPDATE=3, S_DRAW=4,
               S_FETCH=6, S_READ=7, S_CHECK=8, S_MOVE_POS=9, S_MOVE_DIR=10, S_CARD2_PREP=11;
    reg [3:0] state;
    // Retain the legacy pins for standalone simulation clients.
    assign o_bullet_draw=1'b0;
    assign o_bullet_frozen=1'b0;

    // 2. 物理引擎与数据结构
    // ==========================================
    wire [146:0] bullet_q;
    reg [2:0] fetch_pass;
    wire signed [19:0] b_x, b_y;
    wire signed [17:0] b_vx, b_vy;
    wire [1:0] b_mode;
    wire [7:0] b_accel_left;
    wire signed [16:0] b_dir_x, b_dir_y;
    wire [16:0] b_speed;
    wire [9:0] b_age;
    assign {b_x,b_y,b_vx,b_vy,b_mode,b_accel_left,b_dir_x,b_dir_y,b_speed,b_age}=bullet_q;
    reg [N_BULLETS-1:0] b_turn_reverse;
    reg [N_BULLETS-1:0] b_act;
    localparam PTR_WIDTH = (N_BULLETS <= 2) ? 1 : $clog2(N_BULLETS);
    reg [N_BULLETS-1:0] b_grazed;
    (* ram_style = "distributed" *) reg [6:0] graze_clock [0:N_BULLETS-1];
    (* ram_style = "distributed" *) reg [5:0] graze_duration [0:N_BULLETS-1];
    reg graze_pending;
    reg [$clog2(N_BULLETS)-1:0] graze_index_q;
    wire [6:0] graze_count=graze_clock[graze_index_q];
    wire [5:0] graze_time=graze_duration[graze_index_q];
    wire graze_award=graze_count==0 || graze_count>=60 ||
                     (graze_time>=45 && graze_count==30);
    task record_bullet_graze;
        input [$clog2(N_BULLETS)-1:0] index;
        begin
            graze_pending <= 1'b1;
            graze_index_q <= index;
        end
    endtask

    reg [N_BULLETS-1:0] b_freezable;
    reg [N_BULLETS-1:0] b_bounced;

    // 瞄准向量归一化结果: 指向玩家的单位向量 (Q14, 16384 = 1.0)
    // 由后台多周期流水线每帧更新, spawn 时直接取用, 不阻塞主管线。
    reg signed [16:0] r_aim_ux, r_aim_uy;
    assign o_aim_x = r_aim_ux;
    assign o_aim_y = r_aim_uy;
    reg [5:0] card2_mask;
    reg [119:0] card2_x, card2_y;
    reg [11:0] card2_side;
    reg [15:0] card2_rng;
    reg signed [19:0] card2_spawn_x_q,card2_spawn_y_q;
    reg signed [17:0] card2_spawn_vx_q,card2_spawn_vy_q;
    reg signed [16:0] card2_spawn_dir_x_q,card2_spawn_dir_y_q;
    reg [15:0] card2_seed_clock;
    always @(posedge i_clk_25M) begin
        if (!i_rst_n) card2_seed_clock <= 16'h1;
        else card2_seed_clock <= {card2_seed_clock[14:0],card2_seed_clock[15]^card2_seed_clock[13]^card2_seed_clock[12]^card2_seed_clock[10]};
    end
    wire [15:0] card2_rand_high = (card2_rng ^ 16'h9630) - 16'h6553;
    wire [15:0] card2_rand_mid = {card2_rand_high[13:0],card2_rand_high[15:14]};
    wire [15:0] card2_rand_low = (card2_rand_mid ^ 16'h9630) - 16'h6553;
    wire [15:0] card2_next_rng = {card2_rand_low[13:0],card2_rand_low[15:14]};
    wire [37:0] card2_rand_scaled = {card2_rand_high,card2_rand_low} * 6'd50;

    localparam MODE_NORMAL = 2'd0;
    localparam MODE_FREEZE = 2'd1;
    localparam MODE_BOUNCE = 2'd2;
    localparam MODE_ACCEL  = 2'd3;


    reg [PTR_WIDTH-1:0] ptr, spawn_ptr;
    reg [7:0] spawn_cnt, spawn_total;
    reg [PTR_WIDTH-1:0] spawn_scan_cnt;
    reg [7:0] fire_wave, spawn_wave;
    reg [7:0] boss3_delay;
    reg [3:0] boss3_ring, boss3_ring_count;
    reg [6:0] boss3_angle, boss3_spawn_angle, boss3_rng;
    reg [8:0] pattern_timer, spawn_timer;
    reg [2:0] r_phase, qed_point_idx, spawn_qed_point;
    reg [7:0] px_cnt;


    wire [7:0] spawn_idx = spawn_total - spawn_cnt;
    integer card2_i, card2_rank;
    reg [2:0] card2_selected;
    always @(*) begin
        card2_selected = 0;
        card2_rank = 0;
        for (card2_i=0;card2_i<6;card2_i=card2_i+1) begin
            if (card2_mask[card2_i]) begin
                if (card2_rank == spawn_idx) card2_selected = card2_i;
                card2_rank = card2_rank + 1;
            end
        end
    end


    // 坐标映射与边界计算
    wire signed [15:0] int_x = $signed(b_x) >>> 6;
    wire signed [15:0] int_y = $signed(b_y) >>> 6;
    wire signed [15:0] rel_x = int_x - 32;
    wire signed [15:0] rel_y = int_y - 16;

    // Nonspells 2/3 use the 16x16 type-4, color-6 blue sprite.
    localparam [255:0] CARD2_SPRITE_MASK = 256'h07e00ff03ffc7ffc7ffefffefffffffffffffffffffe7ffe7ffc3ff80ff007e0;
    localparam [255:0] CARD2_SPRITE_HIGHLIGHT = 256'h00000000000003c00ff01ff83ff83ff83ff83ff81ff80ff007e0000000000000;
    localparam [255:0] BOSS1_SPRITE_MASK=256'h07e01ff83ffc7ffe7ffeffffffffffffffffffffffff7ffe7ffe3ffc1ff807e0;
    localparam [255:0] BOSS1_SPRITE_HIGHLIGHT=256'h00000000008007e01ff01ff83ff83ffc3ffc3ff83ff81ff00fe001c000000000;
    localparam [255:0] BLUE_ORB_MASK=256'h07e01ff83ffc7ffe7ffeffffffffffffffffffffffff7ffe7ffe3ffc1ff807e0;
    localparam [255:0] BLUE_ORB_HIGHLIGHT=256'h00000000000001c007e00ff01ff81ff81ff81ff01ff007e00380000000000000;
    wire large_stamp = i_pattern_phase == 3'd1 || i_pattern_phase == 3'd3 || i_pattern_phase == 3'd4 || i_pattern_phase == 3'd5;
    wire [3:0] stamp_dx = large_stamp ? px_cnt[3:0] : {2'b0,px_cnt[1:0]};
    wire [3:0] stamp_dy = large_stamp ? px_cnt[7:4] : {2'b0,px_cnt[3:2]};
    wire signed [15:0] stamp_origin = large_stamp ? 16'sd8 : 16'sd0;
    wire signed [15:0] px_x = rel_x + $signed({12'b0,stamp_dx}) - stamp_origin;
    wire signed [15:0] px_y = rel_y + $signed({12'b0,stamp_dy}) - stamp_origin;
    wire stamp_visible = i_pattern_phase == 3'd1 ? BOSS1_SPRITE_MASK[px_cnt] : i_pattern_phase == 3'd4 ? CARD2_SPRITE_MASK[px_cnt] : (i_pattern_phase == 3'd3 || i_pattern_phase == 3'd5) ? BLUE_ORB_MASK[px_cnt] : 1'b1;
    wire px_valid = (px_x >= 0 && px_x < 384 && px_y >= 0 && px_y < 448);
    // Coverage is clipped to the original masks. Preserve per-phase highlights.
    assign o_render_idle = state == S_IDLE && i_pattern_phase == r_phase && !i_clear;
    assign o_stamp_valid = state == S_DRAW && large_stamp && b_act[ptr] && px_valid && stamp_visible;
    assign o_stamp_x=px_x[8:0];
    assign o_stamp_y=px_y[8:0];
    assign o_stamp_highlight=i_pattern_phase==1 ? BOSS1_SPRITE_HIGHLIGHT[px_cnt] :
                             i_pattern_phase==4 ? CARD2_SPRITE_HIGHLIGHT[px_cnt] : BLUE_ORB_HIGHLIGHT[px_cnt];
    // Seven tones within a 16x16 sprite. A precomputed distance map keeps
    // multipliers off the stamp path. Index zero is reserved for transparency.
    function [2:0] radial_tone(input [7:0] pos);
      reg [47:0] row;
      begin
       case(pos[7:4])
        4'd0: row=48'h249249249249;
        4'd1: row=48'h249292491249;
        4'd2: row=48'h24a4dc8da449;
        4'd3: row=48'h253724923689;
        4'd4: row=48'h25396db6c689;
        4'd5: row=48'h29cb76dad8d1;
        4'd6: row=48'h29cbbfff58d1;
        4'd7: row=48'h2a4bbfff5911;
        4'd8: row=48'h2a4bbfff5911;
        4'd9: row=48'h29cbbfff58d1;
        4'd10: row=48'h29cb76dad8d1;
        4'd11: row=48'h25396db6c689;
        4'd12: row=48'h253724923689;
        4'd13: row=48'h24a4dc8da449;
        4'd14: row=48'h249292491249;
        4'd15: row=48'h249249249249;
       endcase
       radial_tone=row[3*pos[3:0]+:3];
      end
    endfunction
    wire [2:0] tone=radial_tone(px_cnt);
    assign o_stamp_shade=o_stamp_highlight ? (tone<5 ? 3'd5 : tone) : (tone>4 ? 3'd4 : tone);
    wire [17:0] px_addr = px_y[8:0] * 10'd384 + px_x[8:0];

    wire signed [15:0] px = {6'b0, i_player_x};
    wire signed [15:0] py = {6'b0, i_player_y};

    wire signed [19:0] boss_fx = $signed({1'b0, i_boss_x, 6'b0});
    wire signed [19:0] boss_fy = $signed({1'b0, i_boss_y, 6'b0});
    wire signed [15:0] aim_dx = ($signed({6'b0, i_player_x}) + 16'sd14) - $signed({6'b0, i_boss_x});
    wire signed [15:0] aim_dy = ($signed({6'b0, i_player_y}) + 16'sd23) - $signed({6'b0, i_boss_y});

    // ==========================================
    // 瞄准向量归一化流水线 (后台多周期, 每帧算一次)
    //   mag = sqrt(dx^2 + dy^2)
    //   ux  = dx * 16384 / mag,  uy = dy * 16384 / mag   (Q14, 16384 = 1.0)
    // 玩家每帧最多移动 4px, 用上一帧算好的单位向量误差不可见, 且不阻塞 spawn 管线。
    // ==========================================
    localparam NS_IDLE=3'd0, NS_LOAD=3'd1, NS_SQRT=3'd2, NS_DIVX=3'd3, NS_DIVY=3'd4;
    reg [2:0]  norm_state;
    reg        n_sx, n_sy;        // dx, dy 符号 (1=负)
    reg [9:0]  n_adx, n_ady;      // |dx|, |dy| (<= ~444)
    // 开方工作寄存器 (10 次迭代, 20bit 被开方数 -> 10bit 根)
    reg [19:0] sq_rad;
    reg [21:0] sq_rem;
    reg [9:0]  sq_root, n_mag;
    reg [3:0]  sq_cnt;
    // 除法工作寄存器 (24 次迭代, |d|<<14 / mag)
    reg [23:0] dv_num;
    reg [10:0] dv_acc;
    reg [16:0] dv_quo;
    reg [4:0]  dv_cnt;

    always @(posedge i_clk_25M) begin
        if (!i_rst_n) begin
            norm_state <= NS_IDLE;
            r_aim_ux <= 17'sd16384; r_aim_uy <= 17'sd0;
            n_sx <= 0; n_sy <= 0; n_adx <= 0; n_ady <= 0;
            sq_rad <= 0; sq_rem <= 0; sq_root <= 0; sq_cnt <= 0; n_mag <= 1;
            dv_num <= 0; dv_acc <= 0; dv_quo <= 0; dv_cnt <= 0;
        end else begin
            case (norm_state)
            NS_IDLE: begin
                if (i_frame_pulse) begin
                    n_sx <= aim_dx[15];
                    n_sy <= aim_dy[15];
                    n_adx <= aim_dx[15] ? (~aim_dx[9:0] + 1'b1) : aim_dx[9:0];
                    n_ady <= aim_dy[15] ? (~aim_dy[9:0] + 1'b1) : aim_dy[9:0];
                    norm_state <= NS_LOAD;
                end
            end
            NS_LOAD: begin
                // 用已锁存的绝对值寄存器算被开方数, 避免内联三元表达式的位宽/取绝对值陷阱。
                sq_rad  <= n_adx*n_adx + n_ady*n_ady;
                sq_rem  <= 0; sq_root <= 0; sq_cnt <= 4'd10;
                norm_state <= NS_SQRT;
            end
            NS_SQRT: begin
                if (sq_cnt != 0) begin
                    // 每周期处理 2 位 (恢复余数法), 共 10 次 -> 10bit 根
                    if ({sq_rem[19:0], sq_rad[19:18]} >= {sq_root, 2'b01}) begin
                        sq_rem  <= {sq_rem[19:0], sq_rad[19:18]} - {sq_root, 2'b01};
                        sq_root <= {sq_root[8:0], 1'b1};
                    end else begin
                        sq_rem  <= {sq_rem[19:0], sq_rad[19:18]};
                        sq_root <= {sq_root[8:0], 1'b0};
                    end
                    sq_rad <= {sq_rad[17:0], 2'b00};
                    sq_cnt <= sq_cnt - 1'b1;
                end else begin
                    n_mag <= (sq_root == 0) ? 10'd1 : sq_root;  // 防除零
                    dv_num <= {n_adx, 14'b0};
                    dv_acc <= 0; dv_quo <= 0; dv_cnt <= 5'd24;
                    norm_state <= NS_DIVX;
                end
            end
            NS_DIVX: begin
                if (dv_cnt != 0) begin
                    if ({dv_acc[9:0], dv_num[23]} >= {1'b0, n_mag}) begin
                        dv_acc <= {dv_acc[9:0], dv_num[23]} - {1'b0, n_mag};
                        dv_quo <= {dv_quo[15:0], 1'b1};
                    end else begin
                        dv_acc <= {dv_acc[9:0], dv_num[23]};
                        dv_quo <= {dv_quo[15:0], 1'b0};
                    end
                    dv_num <= {dv_num[22:0], 1'b0};
                    dv_cnt <= dv_cnt - 1'b1;
                end else begin
                    r_aim_ux <= n_sx ? -$signed({1'b0, dv_quo[15:0]}) : $signed({1'b0, dv_quo[15:0]});
                    dv_num <= {n_ady, 14'b0};
                    dv_acc <= 0; dv_quo <= 0; dv_cnt <= 5'd24;
                    norm_state <= NS_DIVY;
                end
            end
            NS_DIVY: begin
                if (dv_cnt != 0) begin
                    if ({dv_acc[9:0], dv_num[23]} >= {1'b0, n_mag}) begin
                        dv_acc <= {dv_acc[9:0], dv_num[23]} - {1'b0, n_mag};
                        dv_quo <= {dv_quo[15:0], 1'b1};
                    end else begin
                        dv_acc <= {dv_acc[9:0], dv_num[23]};
                        dv_quo <= {dv_quo[15:0], 1'b0};
                    end
                    dv_num <= {dv_num[22:0], 1'b0};
                    dv_cnt <= dv_cnt - 1'b1;
                end else begin
                    r_aim_uy <= n_sy ? -$signed({1'b0, dv_quo[15:0]}) : $signed({1'b0, dv_quo[15:0]});
                    norm_state <= NS_IDLE;
                end
            end
            default: norm_state <= NS_IDLE;
            endcase
        end
    end


    function signed [15:0] clamp18;
        input signed [17:0] v;
        begin
            if (v > 18'sd32767)
                clamp18 = 16'sd32767;
            else if (v < -18'sd32768)
                clamp18 = -16'sd32768;
            else
                clamp18 = v[15:0];
        end
    endfunction

    // ==========================================
    // 旋转矩阵: 由单位中心向量 (ux,uy)=(cosθ,sinθ,Q14) 生成偏转 α 后的定速速度。
    //   vx = SPEED * cos(θ+α),  vy = SPEED * sin(θ+α)
    // 偏移角 code 编码 (对齐 Python 各阶段 angle2 间距):
    //   0=0  ±1=±0.15  ±2=±0.30  ±3=±0.45  ±4=±0.32(阶段2 专用)
    // speed_half = 目标速度×2 的整数 (3.0->6, 3.5->7, 4.5->9), 最终 (rot*speed_half)>>>2。
    // ==========================================
    function signed [16:0] rot_cos;
        input signed [3:0] code;
        begin
            case (code)
                4'sd0:  rot_cos = 17'sd16384;
                4'sd1, -4'sd1: rot_cos = 17'sd16200;  // cos0.15
                4'sd2, -4'sd2: rot_cos = 17'sd15652;  // cos0.30
                4'sd3, -4'sd3: rot_cos = 17'sd14753;  // cos0.45
                default:       rot_cos = 17'sd15552;  // cos0.32
            endcase
        end
    endfunction

    function signed [16:0] rot_sin;
        input signed [3:0] code;
        begin
            case (code)
                4'sd0:   rot_sin = 17'sd0;
                4'sd1:   rot_sin =  17'sd2448;   // sin0.15
                -4'sd1:  rot_sin = -17'sd2448;
                4'sd2:   rot_sin =  17'sd4842;   // sin0.30
                -4'sd2:  rot_sin = -17'sd4842;
                4'sd3:   rot_sin =  17'sd7127;   // sin0.45
                -4'sd3:  rot_sin = -17'sd7127;
                4'sd4:   rot_sin =  17'sd5154;   // sin0.32
                default: rot_sin = -17'sd5154;
            endcase
        end
    endfunction

    function signed [17:0] aimed_vx;
        input signed [16:0] ux, uy;
        input signed [3:0]  code;
        input [3:0]         speed_half;
        reg signed [33:0]   rot;
        begin
            rot = (ux * rot_cos(code) - uy * rot_sin(code)) >>> 14;  // Q14 cos(θ+α)
            aimed_vx = (rot * $signed({1'b0, speed_half})) >>> 2;
        end
    endfunction

    function signed [17:0] aimed_vy;
        input signed [16:0] ux, uy;
        input signed [3:0]  code;
        input [3:0]         speed_half;
        reg signed [33:0]   rot;
        begin
            rot = (uy * rot_cos(code) + ux * rot_sin(code)) >>> 14;  // Q14 sin(θ+α)
            aimed_vy = (rot * $signed({1'b0, speed_half})) >>> 2;
        end
    endfunction

    // 把已是速度单位的向量精确旋转 +0.25rad (阶段4 第二重十字错位角)。
    // cos0.25=15875, sin0.25=4054 (Q14)。模长不变。
    // 注意: 乘积必须用足够宽的中间变量承载, 否则会被截到函数返回位宽(18bit)而高位溢出。
    function signed [17:0] rot025_vx;
        input signed [17:0] vx, vy;
        reg signed [35:0] acc;
        begin
            acc = vx * 36'sd15875 - vy * 36'sd4054;
            rot025_vx = acc >>> 14;
        end
    endfunction
    function signed [17:0] rot025_vy;
        input signed [17:0] vx, vy;
        reg signed [35:0] acc;
        begin
            acc = vx * 36'sd4054 + vy * 36'sd15875;
            rot025_vy = acc >>> 14;
        end
    endfunction


    function signed [17:0] dir8_vx;
        input [2:0] idx;
        input signed [17:0] vx;
        input signed [17:0] vy;
        begin
            case (idx)
                3'd0: dir8_vx = vx;
                3'd1: dir8_vx = (vx - vy) >>> 1;
                3'd2: dir8_vx = -vy;
                3'd3: dir8_vx = (-vx - vy) >>> 1;
                3'd4: dir8_vx = -vx;
                3'd5: dir8_vx = (-vx + vy) >>> 1;
                3'd6: dir8_vx = vy;
                default: dir8_vx = (vx + vy) >>> 1;
            endcase
        end
    endfunction

    function signed [17:0] dir8_vy;
        input [2:0] idx;
        input signed [17:0] vx;
        input signed [17:0] vy;
        begin
            case (idx)
                3'd0: dir8_vy = vy;
                3'd1: dir8_vy = (vx + vy) >>> 1;
                3'd2: dir8_vy = vx;
                3'd3: dir8_vy = (vx - vy) >>> 1;
                3'd4: dir8_vy = -vy;
                3'd5: dir8_vy = (-vx - vy) >>> 1;
                3'd6: dir8_vy = -vx;
                default: dir8_vy = (-vx + vy) >>> 1;
            endcase
        end
    endfunction

    function signed [15:0] circle12_vx;
        input [4:0] idx;
        begin
            case (idx)
                5'd0:  circle12_vx =  16'sd16384;
                5'd1:  circle12_vx =  16'sd14189;
                5'd2:  circle12_vx =  16'sd8192;
                5'd3:  circle12_vx =  16'sd0;
                5'd4:  circle12_vx = -16'sd8192;
                5'd5:  circle12_vx = -16'sd14189;
                5'd6:  circle12_vx = -16'sd16384;
                5'd7:  circle12_vx = -16'sd14189;
                5'd8:  circle12_vx = -16'sd8192;
                5'd9:  circle12_vx =  16'sd0;
                5'd10: circle12_vx =  16'sd8192;
                default: circle12_vx = 16'sd14189;
            endcase
        end
    endfunction

    function signed [15:0] circle12_vy;
        input [4:0] idx;
        begin
            case (idx)
                5'd0:  circle12_vy =  16'sd0;
                5'd1:  circle12_vy =  16'sd8192;
                5'd2:  circle12_vy =  16'sd14189;
                5'd3:  circle12_vy =  16'sd16384;
                5'd4:  circle12_vy =  16'sd14189;
                5'd5:  circle12_vy =  16'sd8192;
                5'd6:  circle12_vy =  16'sd0;
                5'd7:  circle12_vy = -16'sd8192;
                5'd8:  circle12_vy = -16'sd14189;
                5'd9:  circle12_vy = -16'sd16384;
                5'd10: circle12_vy = -16'sd14189;
                default: circle12_vy = -16'sd8192;
            endcase
        end
    endfunction

    function signed [15:0] circle16_vx;
        input [4:0] idx;
        begin
            case (idx[3:0])
                4'd0:  circle16_vx =  16'sd16384;
                4'd1:  circle16_vx =  16'sd15137;
                4'd2:  circle16_vx =  16'sd11585;
                4'd3:  circle16_vx =  16'sd6270;
                4'd4:  circle16_vx =  16'sd0;
                4'd5:  circle16_vx = -16'sd6270;
                4'd6:  circle16_vx = -16'sd11585;
                4'd7:  circle16_vx = -16'sd15137;
                4'd8:  circle16_vx = -16'sd16384;
                4'd9:  circle16_vx = -16'sd15137;
                4'd10: circle16_vx = -16'sd11585;
                4'd11: circle16_vx = -16'sd6270;
                4'd12: circle16_vx =  16'sd0;
                4'd13: circle16_vx =  16'sd6270;
                4'd14: circle16_vx =  16'sd11585;
                default: circle16_vx = 16'sd15137;
            endcase
        end
    endfunction

    function signed [15:0] circle16_vy;
        input [4:0] idx;
        begin
            case (idx[3:0])
                4'd0:  circle16_vy =  16'sd0;
                4'd1:  circle16_vy =  16'sd6270;
                4'd2:  circle16_vy =  16'sd11585;
                4'd3:  circle16_vy =  16'sd15137;
                4'd4:  circle16_vy =  16'sd16384;
                4'd5:  circle16_vy =  16'sd15137;
                4'd6:  circle16_vy =  16'sd11585;
                4'd7:  circle16_vy =  16'sd6270;
                4'd8:  circle16_vy =  16'sd0;
                4'd9:  circle16_vy = -16'sd6270;
                4'd10: circle16_vy = -16'sd11585;
                4'd11: circle16_vy = -16'sd15137;
                4'd12: circle16_vy = -16'sd16384;
                4'd13: circle16_vy = -16'sd15137;
                4'd14: circle16_vy = -16'sd11585;
                default: circle16_vy = -16'sd6270;
            endcase
        end
    endfunction

    function signed [15:0] circle20_vx;
        input [4:0] idx;
        begin
            case (idx)
                5'd0:  circle20_vx =  16'sd19661;
                5'd1:  circle20_vx =  16'sd18700;
                5'd2:  circle20_vx =  16'sd15905;
                5'd3:  circle20_vx =  16'sd11557;
                5'd4:  circle20_vx =  16'sd6075;
                5'd5:  circle20_vx =  16'sd0;
                5'd6:  circle20_vx = -16'sd6075;
                5'd7:  circle20_vx = -16'sd11557;
                5'd8:  circle20_vx = -16'sd15905;
                5'd9:  circle20_vx = -16'sd18700;
                5'd10: circle20_vx = -16'sd19661;
                5'd11: circle20_vx = -16'sd18700;
                5'd12: circle20_vx = -16'sd15905;
                5'd13: circle20_vx = -16'sd11557;
                5'd14: circle20_vx = -16'sd6075;
                5'd15: circle20_vx =  16'sd0;
                5'd16: circle20_vx =  16'sd6075;
                5'd17: circle20_vx =  16'sd11557;
                5'd18: circle20_vx =  16'sd15905;
                default: circle20_vx = 16'sd18700;
            endcase
        end
    endfunction

    function signed [15:0] circle20_vy;
        input [4:0] idx;
        begin
            case (idx)
                5'd0:  circle20_vy =  16'sd0;
                5'd1:  circle20_vy =  16'sd6075;
                5'd2:  circle20_vy =  16'sd11557;
                5'd3:  circle20_vy =  16'sd15905;
                5'd4:  circle20_vy =  16'sd18700;
                5'd5:  circle20_vy =  16'sd19661;
                5'd6:  circle20_vy =  16'sd18700;
                5'd7:  circle20_vy =  16'sd15905;
                5'd8:  circle20_vy =  16'sd11557;
                5'd9:  circle20_vy =  16'sd6075;
                5'd10: circle20_vy =  16'sd0;
                5'd11: circle20_vy = -16'sd6075;
                5'd12: circle20_vy = -16'sd11557;
                5'd13: circle20_vy = -16'sd15905;
                5'd14: circle20_vy = -16'sd18700;
                5'd15: circle20_vy = -16'sd19661;
                5'd16: circle20_vy = -16'sd18700;
                5'd17: circle20_vy = -16'sd15905;
                5'd18: circle20_vy = -16'sd11557;
                default: circle20_vy = -16'sd6075;
            endcase
        end
    endfunction

    function signed [19:0] qed_fx;
        input [2:0] idx;
        begin
            case (idx)
                3'd0: qed_fx = $signed({1'b0, 10'd128, 6'b0});
                3'd1: qed_fx = $signed({1'b0, 10'd320, 6'b0});
                3'd2: qed_fx = $signed({1'b0, 10'd224, 6'b0});
                3'd3: qed_fx = $signed({1'b0, 10'd92,  6'b0});
                3'd4: qed_fx = $signed({1'b0, 10'd356, 6'b0});
                3'd5: qed_fx = $signed({1'b0, 10'd160, 6'b0});
                default: qed_fx = $signed({1'b0, 10'd288, 6'b0});
            endcase
        end
    endfunction

    function signed [19:0] qed_fy;
        input [2:0] idx;
        begin
            case (idx)
                3'd0: qed_fy = $signed({1'b0, 10'd76,  6'b0});
                3'd1: qed_fy = $signed({1'b0, 10'd76,  6'b0});
                3'd2: qed_fy = $signed({1'b0, 10'd116, 6'b0});
                3'd3: qed_fy = $signed({1'b0, 10'd136, 6'b0});
                3'd4: qed_fy = $signed({1'b0, 10'd136, 6'b0});
                3'd5: qed_fy = $signed({1'b0, 10'd166, 6'b0});
                default: qed_fy = $signed({1'b0, 10'd166, 6'b0});
            endcase
        end
    endfunction

    function is_mod6_scatter;
        input [8:0] t;
        begin
            case (t)
                9'd0, 9'd6, 9'd12, 9'd18, 9'd24, 9'd30, 9'd36,
                9'd42, 9'd48, 9'd54, 9'd60, 9'd66, 9'd72, 9'd78:
                    is_mod6_scatter = 1'b1;
                default:
                    is_mod6_scatter = 1'b0;
            endcase
        end
    endfunction

    function is_phase3_aim_shot;
        input [8:0] t;
        begin
            case (t)
                9'd110, 9'd120, 9'd130, 9'd140, 9'd150, 9'd160:
                    is_phase3_aim_shot = 1'b1;
                default:
                    is_phase3_aim_shot = 1'b0;
            endcase
        end
    endfunction

    function [8:0] phase_last_timer;
        input [2:0] phase;
        begin
            case (phase)
                3'd1: phase_last_timer = 9'd179;
                3'd2: phase_last_timer = 9'd89;
                3'd3: phase_last_timer = 9'd179;
                3'd4: phase_last_timer = 9'd7;
                3'd5: phase_last_timer = 9'd59;
                3'd6: phase_last_timer = 9'd59;
                default: phase_last_timer = 9'd59;
            endcase
        end
    endfunction

    // 自机狙单位向量 (归一化结果, Q14) 直接用于旋转矩阵, 不再用旧的 aim_scale。
    // spin 向量: CORDIC 满幅 16384=1.0px, ×1.5 -> 3.0px (阶段4 飞刀 / 阶段3 散弹基准速度)
    wire signed [15:0] spin_vx     = i_vx_raw + (i_vx_raw >>> 1);
    wire signed [15:0] spin_vy     = i_vy_raw + (i_vy_raw >>> 1);
    wire [2:0] cross_idx = {spawn_idx[1:0], 1'b0};
    wire [2:0] scatter_idx = spawn_wave[2:0] + {spawn_idx[1:0], 1'b0};
    wire [4:0] ring16_idx = spawn_idx[3:0];

    reg [7:0] w_spawn_count;
    always @(*) begin
        w_spawn_count = 5'd0;
        if (i_fire_en) begin
            case (i_pattern_phase)
                // Boss1 Easy: 96 bullets every 180 frames, after 60 frames.
                3'd1: begin
                    if (pattern_timer == 9'd60) w_spawn_count = 8'd96;
                end

                // 琪露诺一非: 两波 3 发自机狙 + 40 帧间隔 16 发圆环
                3'd2: begin
                    if (pattern_timer == 9'd0 || pattern_timer == 9'd12)
                        w_spawn_count = 5'd3;
                    else if (pattern_timer == 9'd39 || pattern_timer == 9'd79)
                        w_spawn_count = 5'd16;
                end

                // Second nonspell: one 108-bullet fan every 180 frames.
                3'd3: begin
                    if (pattern_timer == 9'd179) w_spawn_count = 8'd108;
                end

                3'd4: begin
                    w_spawn_count = {7'd0,i_card2_scatter_valid[0]} + {7'd0,i_card2_scatter_valid[1]} +
                                    {7'd0,i_card2_scatter_valid[2]} + {7'd0,i_card2_scatter_valid[3]} +
                                    {7'd0,i_card2_scatter_valid[4]} + {7'd0,i_card2_scatter_valid[5]};
                end

                // 芙兰朵露一非: 60 帧一组，间隔 10 帧的双 20 发圆环
                3'd5: begin
                    if (boss3_delay == 0) w_spawn_count = 8'd50;
                end

                // Q.E.D. 495 波纹: 7 个固定生成点轮换，每 60 帧 12 发反弹圆环
                3'd6: begin
                    if (pattern_timer == 9'd0)
                        w_spawn_count = 5'd12;
                end
                default: w_spawn_count = 5'd0;
            endcase
        end
    end

    // Q14 unit directions for the even-count symmetric fan in Boss2_at.
    function signed [16:0] boss2_dir_x;
        input [7:0] idx;
        begin
            case (idx)
                8'd0: boss2_dir_x = 17'sd455;
                8'd1: boss2_dir_x = -17'sd455;
                8'd2: boss2_dir_x = 17'sd1365;
                8'd3: boss2_dir_x = -17'sd1365;
                8'd4: boss2_dir_x = 17'sd2270;
                8'd5: boss2_dir_x = -17'sd2270;
                8'd6: boss2_dir_x = 17'sd3168;
                8'd7: boss2_dir_x = -17'sd3168;
                8'd8: boss2_dir_x = 17'sd4057;
                8'd9: boss2_dir_x = -17'sd4057;
                8'd10: boss2_dir_x = 17'sd4933;
                8'd11: boss2_dir_x = -17'sd4933;
                8'd12: boss2_dir_x = 17'sd5793;
                8'd13: boss2_dir_x = -17'sd5793;
                8'd14: boss2_dir_x = 17'sd6636;
                8'd15: boss2_dir_x = -17'sd6636;
                8'd16: boss2_dir_x = 17'sd7458;
                8'd17: boss2_dir_x = -17'sd7458;
                8'd18: boss2_dir_x = 17'sd8258;
                8'd19: boss2_dir_x = -17'sd8258;
                8'd20: boss2_dir_x = 17'sd9031;
                8'd21: boss2_dir_x = -17'sd9031;
                8'd22: boss2_dir_x = 17'sd9777;
                8'd23: boss2_dir_x = -17'sd9777;
                8'd24: boss2_dir_x = 17'sd10493;
                8'd25: boss2_dir_x = -17'sd10493;
                8'd26: boss2_dir_x = 17'sd11176;
                8'd27: boss2_dir_x = -17'sd11176;
                8'd28: boss2_dir_x = 17'sd11824;
                8'd29: boss2_dir_x = -17'sd11824;
                8'd30: boss2_dir_x = 17'sd12436;
                8'd31: boss2_dir_x = -17'sd12436;
                8'd32: boss2_dir_x = 17'sd13010;
                8'd33: boss2_dir_x = -17'sd13010;
                8'd34: boss2_dir_x = 17'sd13543;
                8'd35: boss2_dir_x = -17'sd13543;
                8'd36: boss2_dir_x = 17'sd14035;
                8'd37: boss2_dir_x = -17'sd14035;
                8'd38: boss2_dir_x = 17'sd14483;
                8'd39: boss2_dir_x = -17'sd14483;
                8'd40: boss2_dir_x = 17'sd14886;
                8'd41: boss2_dir_x = -17'sd14886;
                8'd42: boss2_dir_x = 17'sd15243;
                8'd43: boss2_dir_x = -17'sd15243;
                8'd44: boss2_dir_x = 17'sd15554;
                8'd45: boss2_dir_x = -17'sd15554;
                8'd46: boss2_dir_x = 17'sd15816;
                8'd47: boss2_dir_x = -17'sd15816;
                8'd48: boss2_dir_x = 17'sd16029;
                8'd49: boss2_dir_x = -17'sd16029;
                8'd50: boss2_dir_x = 17'sd16193;
                8'd51: boss2_dir_x = -17'sd16193;
                8'd52: boss2_dir_x = 17'sd16306;
                8'd53: boss2_dir_x = -17'sd16306;
                8'd54: boss2_dir_x = 17'sd16370;
                8'd55: boss2_dir_x = -17'sd16370;
                8'd56: boss2_dir_x = 17'sd16382;
                8'd57: boss2_dir_x = -17'sd16382;
                8'd58: boss2_dir_x = 17'sd16344;
                8'd59: boss2_dir_x = -17'sd16344;
                8'd60: boss2_dir_x = 17'sd16256;
                8'd61: boss2_dir_x = -17'sd16256;
                8'd62: boss2_dir_x = 17'sd16117;
                8'd63: boss2_dir_x = -17'sd16117;
                8'd64: boss2_dir_x = 17'sd15929;
                8'd65: boss2_dir_x = -17'sd15929;
                8'd66: boss2_dir_x = 17'sd15691;
                8'd67: boss2_dir_x = -17'sd15691;
                8'd68: boss2_dir_x = 17'sd15405;
                8'd69: boss2_dir_x = -17'sd15405;
                8'd70: boss2_dir_x = 17'sd15071;
                8'd71: boss2_dir_x = -17'sd15071;
                8'd72: boss2_dir_x = 17'sd14690;
                8'd73: boss2_dir_x = -17'sd14690;
                8'd74: boss2_dir_x = 17'sd14264;
                8'd75: boss2_dir_x = -17'sd14264;
                8'd76: boss2_dir_x = 17'sd13794;
                8'd77: boss2_dir_x = -17'sd13794;
                8'd78: boss2_dir_x = 17'sd13282;
                8'd79: boss2_dir_x = -17'sd13282;
                8'd80: boss2_dir_x = 17'sd12728;
                8'd81: boss2_dir_x = -17'sd12728;
                8'd82: boss2_dir_x = 17'sd12135;
                8'd83: boss2_dir_x = -17'sd12135;
                8'd84: boss2_dir_x = 17'sd11504;
                8'd85: boss2_dir_x = -17'sd11504;
                8'd86: boss2_dir_x = 17'sd10838;
                8'd87: boss2_dir_x = -17'sd10838;
                8'd88: boss2_dir_x = 17'sd10139;
                8'd89: boss2_dir_x = -17'sd10139;
                8'd90: boss2_dir_x = 17'sd9408;
                8'd91: boss2_dir_x = -17'sd9408;
                8'd92: boss2_dir_x = 17'sd8648;
                8'd93: boss2_dir_x = -17'sd8648;
                8'd94: boss2_dir_x = 17'sd7861;
                8'd95: boss2_dir_x = -17'sd7861;
                8'd96: boss2_dir_x = 17'sd7050;
                8'd97: boss2_dir_x = -17'sd7050;
                8'd98: boss2_dir_x = 17'sd6217;
                8'd99: boss2_dir_x = -17'sd6217;
                8'd100: boss2_dir_x = 17'sd5365;
                8'd101: boss2_dir_x = -17'sd5365;
                8'd102: boss2_dir_x = 17'sd4497;
                8'd103: boss2_dir_x = -17'sd4497;
                8'd104: boss2_dir_x = 17'sd3614;
                8'd105: boss2_dir_x = -17'sd3614;
                8'd106: boss2_dir_x = 17'sd2720;
                8'd107: boss2_dir_x = -17'sd2720;
                default: boss2_dir_x = 0;
            endcase
        end
    endfunction
    function signed [16:0] boss2_dir_y;
        input [7:0] idx;
        begin
            case (idx)
                8'd0: boss2_dir_y = -17'sd16378;
                8'd1: boss2_dir_y = -17'sd16378;
                8'd2: boss2_dir_y = -17'sd16327;
                8'd3: boss2_dir_y = -17'sd16327;
                8'd4: boss2_dir_y = -17'sd16226;
                8'd5: boss2_dir_y = -17'sd16226;
                8'd6: boss2_dir_y = -17'sd16075;
                8'd7: boss2_dir_y = -17'sd16075;
                8'd8: boss2_dir_y = -17'sd15874;
                8'd9: boss2_dir_y = -17'sd15874;
                8'd10: boss2_dir_y = -17'sd15624;
                8'd11: boss2_dir_y = -17'sd15624;
                8'd12: boss2_dir_y = -17'sd15326;
                8'd13: boss2_dir_y = -17'sd15326;
                8'd14: boss2_dir_y = -17'sd14980;
                8'd15: boss2_dir_y = -17'sd14980;
                8'd16: boss2_dir_y = -17'sd14588;
                8'd17: boss2_dir_y = -17'sd14588;
                8'd18: boss2_dir_y = -17'sd14151;
                8'd19: boss2_dir_y = -17'sd14151;
                8'd20: boss2_dir_y = -17'sd13670;
                8'd21: boss2_dir_y = -17'sd13670;
                8'd22: boss2_dir_y = -17'sd13147;
                8'd23: boss2_dir_y = -17'sd13147;
                8'd24: boss2_dir_y = -17'sd12583;
                8'd25: boss2_dir_y = -17'sd12583;
                8'd26: boss2_dir_y = -17'sd11981;
                8'd27: boss2_dir_y = -17'sd11981;
                8'd28: boss2_dir_y = -17'sd11341;
                8'd29: boss2_dir_y = -17'sd11341;
                8'd30: boss2_dir_y = -17'sd10667;
                8'd31: boss2_dir_y = -17'sd10667;
                8'd32: boss2_dir_y = -17'sd9959;
                8'd33: boss2_dir_y = -17'sd9959;
                8'd34: boss2_dir_y = -17'sd9220;
                8'd35: boss2_dir_y = -17'sd9220;
                8'd36: boss2_dir_y = -17'sd8454;
                8'd37: boss2_dir_y = -17'sd8454;
                8'd38: boss2_dir_y = -17'sd7661;
                8'd39: boss2_dir_y = -17'sd7661;
                8'd40: boss2_dir_y = -17'sd6844;
                8'd41: boss2_dir_y = -17'sd6844;
                8'd42: boss2_dir_y = -17'sd6006;
                8'd43: boss2_dir_y = -17'sd6006;
                8'd44: boss2_dir_y = -17'sd5149;
                8'd45: boss2_dir_y = -17'sd5149;
                8'd46: boss2_dir_y = -17'sd4277;
                8'd47: boss2_dir_y = -17'sd4277;
                8'd48: boss2_dir_y = -17'sd3392;
                8'd49: boss2_dir_y = -17'sd3392;
                8'd50: boss2_dir_y = -17'sd2496;
                8'd51: boss2_dir_y = -17'sd2496;
                8'd52: boss2_dir_y = -17'sd1592;
                8'd53: boss2_dir_y = -17'sd1592;
                8'd54: boss2_dir_y = -17'sd683;
                8'd55: boss2_dir_y = -17'sd683;
                8'd56: boss2_dir_y = 17'sd228;
                8'd57: boss2_dir_y = 17'sd228;
                8'd58: boss2_dir_y = 17'sd1138;
                8'd59: boss2_dir_y = 17'sd1138;
                8'd60: boss2_dir_y = 17'sd2044;
                8'd61: boss2_dir_y = 17'sd2044;
                8'd62: boss2_dir_y = 17'sd2945;
                8'd63: boss2_dir_y = 17'sd2945;
                8'd64: boss2_dir_y = 17'sd3836;
                8'd65: boss2_dir_y = 17'sd3836;
                8'd66: boss2_dir_y = 17'sd4715;
                8'd67: boss2_dir_y = 17'sd4715;
                8'd68: boss2_dir_y = 17'sd5580;
                8'd69: boss2_dir_y = 17'sd5580;
                8'd70: boss2_dir_y = 17'sd6427;
                8'd71: boss2_dir_y = 17'sd6427;
                8'd72: boss2_dir_y = 17'sd7255;
                8'd73: boss2_dir_y = 17'sd7255;
                8'd74: boss2_dir_y = 17'sd8060;
                8'd75: boss2_dir_y = 17'sd8060;
                8'd76: boss2_dir_y = 17'sd8840;
                8'd77: boss2_dir_y = 17'sd8840;
                8'd78: boss2_dir_y = 17'sd9593;
                8'd79: boss2_dir_y = 17'sd9593;
                8'd80: boss2_dir_y = 17'sd10317;
                8'd81: boss2_dir_y = 17'sd10317;
                8'd82: boss2_dir_y = 17'sd11008;
                8'd83: boss2_dir_y = 17'sd11008;
                8'd84: boss2_dir_y = 17'sd11665;
                8'd85: boss2_dir_y = 17'sd11665;
                8'd86: boss2_dir_y = 17'sd12287;
                8'd87: boss2_dir_y = 17'sd12287;
                8'd88: boss2_dir_y = 17'sd12870;
                8'd89: boss2_dir_y = 17'sd12870;
                8'd90: boss2_dir_y = 17'sd13414;
                8'd91: boss2_dir_y = 17'sd13414;
                8'd92: boss2_dir_y = 17'sd13916;
                8'd93: boss2_dir_y = 17'sd13916;
                8'd94: boss2_dir_y = 17'sd14375;
                8'd95: boss2_dir_y = 17'sd14375;
                8'd96: boss2_dir_y = 17'sd14790;
                8'd97: boss2_dir_y = 17'sd14790;
                8'd98: boss2_dir_y = 17'sd15159;
                8'd99: boss2_dir_y = 17'sd15159;
                8'd100: boss2_dir_y = 17'sd15481;
                8'd101: boss2_dir_y = 17'sd15481;
                8'd102: boss2_dir_y = 17'sd15755;
                8'd103: boss2_dir_y = 17'sd15755;
                8'd104: boss2_dir_y = 17'sd15980;
                8'd105: boss2_dir_y = 17'sd15980;
                8'd106: boss2_dir_y = 17'sd16157;
                8'd107: boss2_dir_y = 17'sd16157;
                default: boss2_dir_y = 0;
            endcase
        end
    endfunction
    wire signed [16:0] boss2_x = boss2_dir_x(spawn_idx);
    wire signed [16:0] boss2_y = boss2_dir_y(spawn_idx);
    wire signed [35:0] turn_x_product = $signed(b_dir_x) * 36'sd16382 +
        (b_turn_reverse[ptr] ? 1 : -1) * $signed(b_dir_y) * 36'sd286;
    wire signed [35:0] turn_y_product = $signed(b_dir_y) * 36'sd16382 +
        (b_turn_reverse[ptr] ? -1 : 1) * $signed(b_dir_x) * 36'sd286;
    wire signed [33:0] boss2_velocity_x = $signed(b_dir_x) * $signed({1'b0, b_speed});
    wire signed [33:0] boss2_velocity_y = $signed(b_dir_y) * $signed({1'b0, b_speed});
    // 100 angles represent half of the spacing of a 50-bullet ring.
    function signed [17:0] boss3_cos;
        input [6:0] angle;
        begin
            case (angle)
                7'd0: boss3_cos = 18'sd16384;
                7'd1: boss3_cos = 18'sd16352;
                7'd2: boss3_cos = 18'sd16255;
                7'd3: boss3_cos = 18'sd16094;
                7'd4: boss3_cos = 18'sd15869;
                7'd5: boss3_cos = 18'sd15582;
                7'd6: boss3_cos = 18'sd15233;
                7'd7: boss3_cos = 18'sd14825;
                7'd8: boss3_cos = 18'sd14357;
                7'd9: boss3_cos = 18'sd13833;
                7'd10: boss3_cos = 18'sd13255;
                7'd11: boss3_cos = 18'sd12624;
                7'd12: boss3_cos = 18'sd11943;
                7'd13: boss3_cos = 18'sd11216;
                7'd14: boss3_cos = 18'sd10444;
                7'd15: boss3_cos = 18'sd9630;
                7'd16: boss3_cos = 18'sd8779;
                7'd17: boss3_cos = 18'sd7893;
                7'd18: boss3_cos = 18'sd6976;
                7'd19: boss3_cos = 18'sd6031;
                7'd20: boss3_cos = 18'sd5063;
                7'd21: boss3_cos = 18'sd4075;
                7'd22: boss3_cos = 18'sd3070;
                7'd23: boss3_cos = 18'sd2053;
                7'd24: boss3_cos = 18'sd1029;
                7'd25: boss3_cos = 18'sd0;
                7'd26: boss3_cos = -18'sd1029;
                7'd27: boss3_cos = -18'sd2053;
                7'd28: boss3_cos = -18'sd3070;
                7'd29: boss3_cos = -18'sd4075;
                7'd30: boss3_cos = -18'sd5063;
                7'd31: boss3_cos = -18'sd6031;
                7'd32: boss3_cos = -18'sd6976;
                7'd33: boss3_cos = -18'sd7893;
                7'd34: boss3_cos = -18'sd8779;
                7'd35: boss3_cos = -18'sd9630;
                7'd36: boss3_cos = -18'sd10444;
                7'd37: boss3_cos = -18'sd11216;
                7'd38: boss3_cos = -18'sd11943;
                7'd39: boss3_cos = -18'sd12624;
                7'd40: boss3_cos = -18'sd13255;
                7'd41: boss3_cos = -18'sd13833;
                7'd42: boss3_cos = -18'sd14357;
                7'd43: boss3_cos = -18'sd14825;
                7'd44: boss3_cos = -18'sd15233;
                7'd45: boss3_cos = -18'sd15582;
                7'd46: boss3_cos = -18'sd15869;
                7'd47: boss3_cos = -18'sd16094;
                7'd48: boss3_cos = -18'sd16255;
                7'd49: boss3_cos = -18'sd16352;
                7'd50: boss3_cos = -18'sd16384;
                7'd51: boss3_cos = -18'sd16352;
                7'd52: boss3_cos = -18'sd16255;
                7'd53: boss3_cos = -18'sd16094;
                7'd54: boss3_cos = -18'sd15869;
                7'd55: boss3_cos = -18'sd15582;
                7'd56: boss3_cos = -18'sd15233;
                7'd57: boss3_cos = -18'sd14825;
                7'd58: boss3_cos = -18'sd14357;
                7'd59: boss3_cos = -18'sd13833;
                7'd60: boss3_cos = -18'sd13255;
                7'd61: boss3_cos = -18'sd12624;
                7'd62: boss3_cos = -18'sd11943;
                7'd63: boss3_cos = -18'sd11216;
                7'd64: boss3_cos = -18'sd10444;
                7'd65: boss3_cos = -18'sd9630;
                7'd66: boss3_cos = -18'sd8779;
                7'd67: boss3_cos = -18'sd7893;
                7'd68: boss3_cos = -18'sd6976;
                7'd69: boss3_cos = -18'sd6031;
                7'd70: boss3_cos = -18'sd5063;
                7'd71: boss3_cos = -18'sd4075;
                7'd72: boss3_cos = -18'sd3070;
                7'd73: boss3_cos = -18'sd2053;
                7'd74: boss3_cos = -18'sd1029;
                7'd75: boss3_cos = 18'sd0;
                7'd76: boss3_cos = 18'sd1029;
                7'd77: boss3_cos = 18'sd2053;
                7'd78: boss3_cos = 18'sd3070;
                7'd79: boss3_cos = 18'sd4075;
                7'd80: boss3_cos = 18'sd5063;
                7'd81: boss3_cos = 18'sd6031;
                7'd82: boss3_cos = 18'sd6976;
                7'd83: boss3_cos = 18'sd7893;
                7'd84: boss3_cos = 18'sd8779;
                7'd85: boss3_cos = 18'sd9630;
                7'd86: boss3_cos = 18'sd10444;
                7'd87: boss3_cos = 18'sd11216;
                7'd88: boss3_cos = 18'sd11943;
                7'd89: boss3_cos = 18'sd12624;
                7'd90: boss3_cos = 18'sd13255;
                7'd91: boss3_cos = 18'sd13833;
                7'd92: boss3_cos = 18'sd14357;
                7'd93: boss3_cos = 18'sd14825;
                7'd94: boss3_cos = 18'sd15233;
                7'd95: boss3_cos = 18'sd15582;
                7'd96: boss3_cos = 18'sd15869;
                7'd97: boss3_cos = 18'sd16094;
                7'd98: boss3_cos = 18'sd16255;
                7'd99: boss3_cos = 18'sd16352;
                default: boss3_cos = 0;
            endcase
        end
    endfunction
    wire [8:0] boss3_sum = boss3_spawn_angle + {spawn_idx, 1'b0};
    wire [6:0] boss3_index = boss3_sum >= 200 ? boss3_sum - 200 :
                             boss3_sum >= 100 ? boss3_sum - 100 : boss3_sum;
    wire [7:0] boss3_y_index_sum = boss3_index + 8'd75;
    wire [6:0] boss3_y_index = boss3_y_index_sum >= 100 ? boss3_y_index_sum - 100 : boss3_y_index_sum;
    wire [1:0] card2_direction = card2_side[card2_selected*2 +: 2];
    wire [6:0] card2_base = card2_direction == 0 ? 0 : card2_direction == 1 ? 50 :
                                card2_direction == 2 ? 25 : 75;
    wire signed [9:0] card2_angle_raw = $signed({1'b0,card2_base}) + $signed({1'b0,card2_rand_scaled[37:32]}) - 10'sd25;
    wire [6:0] card2_angle = card2_angle_raw < 0 ? card2_angle_raw + 100 :
                              card2_angle_raw >= 100 ? card2_angle_raw - 100 : card2_angle_raw;
    wire [7:0] card2_sin_raw = card2_angle + 8'd75;
    wire [6:0] card2_sin_index = card2_sin_raw >= 100 ? card2_sin_raw - 100 : card2_sin_raw;
    // Exact 96-way Easy ring, Q14; phase starts pointing down.
    function signed [16:0] boss1_cos;
        input [6:0] idx;
        begin
            case (idx)
                7'd0: boss1_cos=17'sd16384;
                7'd1: boss1_cos=17'sd16349;
                7'd2: boss1_cos=17'sd16244;
                7'd3: boss1_cos=17'sd16069;
                7'd4: boss1_cos=17'sd15826;
                7'd5: boss1_cos=17'sd15515;
                7'd6: boss1_cos=17'sd15137;
                7'd7: boss1_cos=17'sd14694;
                7'd8: boss1_cos=17'sd14189;
                7'd9: boss1_cos=17'sd13623;
                7'd10: boss1_cos=17'sd12998;
                7'd11: boss1_cos=17'sd12318;
                7'd12: boss1_cos=17'sd11585;
                7'd13: boss1_cos=17'sd10803;
                7'd14: boss1_cos=17'sd9974;
                7'd15: boss1_cos=17'sd9102;
                7'd16: boss1_cos=17'sd8192;
                7'd17: boss1_cos=17'sd7246;
                7'd18: boss1_cos=17'sd6270;
                7'd19: boss1_cos=17'sd5266;
                7'd20: boss1_cos=17'sd4240;
                7'd21: boss1_cos=17'sd3196;
                7'd22: boss1_cos=17'sd2139;
                7'd23: boss1_cos=17'sd1072;
                7'd24: boss1_cos=17'sd0;
                7'd25: boss1_cos=-17'sd1072;
                7'd26: boss1_cos=-17'sd2139;
                7'd27: boss1_cos=-17'sd3196;
                7'd28: boss1_cos=-17'sd4240;
                7'd29: boss1_cos=-17'sd5266;
                7'd30: boss1_cos=-17'sd6270;
                7'd31: boss1_cos=-17'sd7246;
                7'd32: boss1_cos=-17'sd8192;
                7'd33: boss1_cos=-17'sd9102;
                7'd34: boss1_cos=-17'sd9974;
                7'd35: boss1_cos=-17'sd10803;
                7'd36: boss1_cos=-17'sd11585;
                7'd37: boss1_cos=-17'sd12318;
                7'd38: boss1_cos=-17'sd12998;
                7'd39: boss1_cos=-17'sd13623;
                7'd40: boss1_cos=-17'sd14189;
                7'd41: boss1_cos=-17'sd14694;
                7'd42: boss1_cos=-17'sd15137;
                7'd43: boss1_cos=-17'sd15515;
                7'd44: boss1_cos=-17'sd15826;
                7'd45: boss1_cos=-17'sd16069;
                7'd46: boss1_cos=-17'sd16244;
                7'd47: boss1_cos=-17'sd16349;
                7'd48: boss1_cos=-17'sd16384;
                7'd49: boss1_cos=-17'sd16349;
                7'd50: boss1_cos=-17'sd16244;
                7'd51: boss1_cos=-17'sd16069;
                7'd52: boss1_cos=-17'sd15826;
                7'd53: boss1_cos=-17'sd15515;
                7'd54: boss1_cos=-17'sd15137;
                7'd55: boss1_cos=-17'sd14694;
                7'd56: boss1_cos=-17'sd14189;
                7'd57: boss1_cos=-17'sd13623;
                7'd58: boss1_cos=-17'sd12998;
                7'd59: boss1_cos=-17'sd12318;
                7'd60: boss1_cos=-17'sd11585;
                7'd61: boss1_cos=-17'sd10803;
                7'd62: boss1_cos=-17'sd9974;
                7'd63: boss1_cos=-17'sd9102;
                7'd64: boss1_cos=-17'sd8192;
                7'd65: boss1_cos=-17'sd7246;
                7'd66: boss1_cos=-17'sd6270;
                7'd67: boss1_cos=-17'sd5266;
                7'd68: boss1_cos=-17'sd4240;
                7'd69: boss1_cos=-17'sd3196;
                7'd70: boss1_cos=-17'sd2139;
                7'd71: boss1_cos=-17'sd1072;
                7'd72: boss1_cos=-17'sd0;
                7'd73: boss1_cos=17'sd1072;
                7'd74: boss1_cos=17'sd2139;
                7'd75: boss1_cos=17'sd3196;
                7'd76: boss1_cos=17'sd4240;
                7'd77: boss1_cos=17'sd5266;
                7'd78: boss1_cos=17'sd6270;
                7'd79: boss1_cos=17'sd7246;
                7'd80: boss1_cos=17'sd8192;
                7'd81: boss1_cos=17'sd9102;
                7'd82: boss1_cos=17'sd9974;
                7'd83: boss1_cos=17'sd10803;
                7'd84: boss1_cos=17'sd11585;
                7'd85: boss1_cos=17'sd12318;
                7'd86: boss1_cos=17'sd12998;
                7'd87: boss1_cos=17'sd13623;
                7'd88: boss1_cos=17'sd14189;
                7'd89: boss1_cos=17'sd14694;
                7'd90: boss1_cos=17'sd15137;
                7'd91: boss1_cos=17'sd15515;
                7'd92: boss1_cos=17'sd15826;
                7'd93: boss1_cos=17'sd16069;
                7'd94: boss1_cos=17'sd16244;
                7'd95: boss1_cos=17'sd16349;
                default: boss1_cos=0;
            endcase
        end
    endfunction
    wire [7:0] boss1_x_index_sum=spawn_idx+24;
    wire [6:0] boss1_x_index=boss1_x_index_sum>=96?boss1_x_index_sum-96:boss1_x_index_sum;
    wire signed [16:0] boss1_ux=boss1_cos(boss1_x_index);
    wire signed [16:0] boss1_uy=boss1_cos(spawn_idx[6:0]);
    wire signed [17:0] card2_ux = boss3_cos(card2_angle);
    wire signed [17:0] card2_uy = boss3_cos(card2_sin_index);
    reg signed [19:0] w_spawn_x, w_spawn_y;
    reg signed [17:0] w_spawn_vx, w_spawn_vy;
    reg [1:0] w_spawn_mode;
    reg w_spawn_freezable;
    reg signed [3:0] fan_off;

    always @(*) begin
        w_spawn_x = boss_fx;
        w_spawn_y = boss_fy;
        w_spawn_vx = spin_vx;
        w_spawn_vy = spin_vy;
        w_spawn_mode = MODE_NORMAL;
        w_spawn_freezable = 1'b0;
        fan_off = 4'sd0;

        case (i_pattern_phase)
        3'd1: begin
            // Boss1_at: 96-way ring, downward starting angle, radius 24.
            w_spawn_x = boss_fx + (($signed(boss1_ux) * 32'sd1024) >>> 14);
            w_spawn_y = boss_fy + (($signed(boss1_uy) * 32'sd1024) >>> 14);
            // The transform places the seed four velocities behind its 24px radius.
            // Lower seven velocity bits carry subpixel position during movement.
            w_spawn_vx = 0; w_spawn_vy = 0;
        end

        3'd2: begin
            if (spawn_total == 5'd16) begin
                // 16 发圆环, speed=2.0, circle16 表幅值 16384=2.0px, 本来就对。
                w_spawn_vx = circle16_vx(ring16_idx);
                w_spawn_vy = circle16_vy(ring16_idx);
            end else begin
                // 自机狙 3 发: count1=3, angle2=0.32, speed=3.5 (speed_half=7)。
                // base = {0, -0.32, +0.32} -> code {0, -4, +4}。
                case (spawn_idx)
                    5'd0: fan_off =  4'sd0;
                    5'd1: fan_off = -4'sd4;
                    default: fan_off = 4'sd4;
                endcase
                w_spawn_vx = aimed_vx(r_aim_ux, r_aim_uy, fan_off, 4'd7);
                w_spawn_vy = aimed_vy(r_aim_ux, r_aim_uy, fan_off, 4'd7);
            end
        end

        3'd3: begin
            // Radius 24 pixels, initial speed 2 pixels/frame.
            w_spawn_x = boss_fx + (($signed(boss2_x) * 32'sd1536) >>> 14);
            w_spawn_y = boss_fy + (($signed(boss2_y) * 32'sd1536) >>> 14);
            w_spawn_vx = boss2_x;
            w_spawn_vy = boss2_y;
        end

        3'd4: begin
            w_spawn_x = $signed(card2_x[card2_selected*20 +: 20]);
            w_spawn_y = $signed(card2_y[card2_selected*20 +: 20]);
            w_spawn_vx = card2_ux;
            w_spawn_vy = card2_uy;
        end

        3'd5: begin
            w_spawn_vx = boss3_cos(boss3_index);
            w_spawn_vy = boss3_cos(boss3_y_index);
        end

        3'd6: begin
            w_spawn_x = qed_fx(spawn_qed_point);
            w_spawn_y = qed_fy(spawn_qed_point);
            w_spawn_vx = circle12_vx(spawn_idx);
            w_spawn_vy = circle12_vy(spawn_idx);
            w_spawn_mode = MODE_BOUNCE;
        end
        endcase
    end

    // ==========================================
    // 3. GPU 管线状态机控制
    // ==========================================
    wire [16:0] boss1_speed_next=(b_age>=45 && b_age<165) ?
        b_speed + ((b_age % 15)<8 ? 17'd137 : 17'd136) : b_speed;
    wire [17:0] boss1_step_speed=b_age<15 ? (b_speed>>1) :
        b_age==15 ? b_speed+(b_speed>>1) : boss1_speed_next;
    reg [17:0] boss1_step_speed_q;
    wire signed [35:0] boss1_step_x_product_q=$signed(b_dir_x)*$signed({1'b0,boss1_step_speed_q});
    wire signed [35:0] boss1_step_y_product_q=$signed(b_dir_y)*$signed({1'b0,boss1_step_speed_q});
    wire signed [21:0] boss1_step_x_next=(boss1_step_x_product_q>>>14)+$signed({1'b0,b_vx[6:0]});
    wire signed [21:0] boss1_step_y_next=(boss1_step_y_product_q>>>14)+$signed({1'b0,b_vy[6:0]});
    reg signed [21:0] boss1_step_x_q,boss1_step_y_q;
    wire signed [19:0] boss1_move_next_x=b_x+(boss1_step_x_q>>>7);
    wire signed [19:0] boss1_move_next_y=b_y+(boss1_step_y_q>>>7);
    reg signed [19:0] next_x, next_y;
    reg signed [17:0] next_vx, next_vy;
    reg [1:0] next_mode;
    reg [7:0] next_accel;
    reg signed [16:0] next_dir_x, next_dir_y;
    reg [16:0] next_speed;
    reg [9:0] next_age;
    reg signed [19:0] boss1_next_x_q,boss1_next_y_q;
    wire circle_hit,circle_graze,boss1_circle_hit,boss1_circle_graze;
    player_bullet_collision u_projectile_collision(.bullet_x(next_x),.bullet_y(next_y),
        .player_x(i_player_x),.player_y(i_player_y),.player_fx(i_player_fx),.player_fy(i_player_fy),.radius_kind(2'd0),.hit(circle_hit),.graze(circle_graze));
    player_bullet_collision u_boss1_collision(.bullet_x(boss1_next_x_q),.bullet_y(boss1_next_y_q),
        .player_x(i_player_x),.player_y(i_player_y),.player_fx(i_player_fx),.player_fy(i_player_fy),.radius_kind(2'd0),.hit(boss1_circle_hit),.graze(boss1_circle_graze));
    wire bounce_x = (int_x <= 32 && b_vx < 0) || (int_x >= 412 && b_vx > 0);
    wire bounce_y = int_y <= 16 && b_vy < 0;
    always @* begin
        {next_x,next_y,next_vx,next_vy,next_mode,next_accel,next_dir_x,next_dir_y,next_speed,next_age}=bullet_q;
        if (b_age != 1023) next_age = b_age + 1'b1;
        if (i_pattern_phase == 3'd4 || i_pattern_phase == 3'd3 || i_pattern_phase == 3'd1) begin
            next_x = b_x + (boss2_velocity_x >>> 21);
            next_y = b_y + (boss2_velocity_y >>> 21);
            if (i_pattern_phase == 3'd1) begin
                // Phase 1 position and velocity are written by the pipelined
                // S_MOVE_DIR/S_MOVE_POS path below.
                next_speed=boss1_speed_next;
            end else if (i_pattern_phase == 3'd4) begin
                if (b_age < 30) next_speed = b_speed - 17'd273;
                else if (b_age < 120) next_speed = b_speed + 17'd246;
            end else if (b_age >= 30 && b_age < 220) begin
                next_dir_x = turn_x_product >>> 14;
                next_dir_y = turn_y_product >>> 14;
                next_speed = b_speed + 17'd410;
            end
        end else if (b_mode != MODE_FREEZE) begin
            next_x = b_x + (b_vx >>> 7);
            next_y = b_y + (b_vy >>> 7);
            if (b_mode == MODE_ACCEL) begin
                next_vx = b_vx + (circle16_vx(ptr[3:0]) >>> 6);
                next_vy = b_vy + (circle16_vy(ptr[3:0]) >>> 6);
            end else if (b_accel_left != 0) begin
                next_vx = b_vx + ACCEL_X;
                next_vy = b_vy + ACCEL_Y;
                next_accel = b_accel_left - 1'b1;
            end
            if (b_mode == MODE_BOUNCE && (bounce_x || bounce_y)) begin
                if (b_bounced[ptr]) next_mode = MODE_NORMAL;
                else begin
                    if (bounce_x) next_vx = -b_vx;
                    if (bounce_y) next_vy = -b_vy;
                end
            end
        end
    end
    wire store_spawn = state == S_SPAWN && spawn_cnt != 0 && !b_act[spawn_ptr];
    wire store_update = (state == S_UPDATE && b_act[ptr] && i_pattern_phase != 3'd1) ||
                        (state == S_MOVE_POS && b_act[ptr]);
    wire [PTR_WIDTH-1:0] store_addr = store_spawn ? spawn_ptr : ptr;
    wire [16:0] store_dir_x = i_pattern_phase == 3'd1 ? boss1_ux : i_pattern_phase == 3'd4 ? card2_ux : boss2_x;
    wire [16:0] store_dir_y = i_pattern_phase == 3'd1 ? boss1_uy : i_pattern_phase == 3'd4 ? card2_uy : boss2_y;
    wire signed [19:0] spawn_x_data=(i_pattern_phase==3'd4)?card2_spawn_x_q:w_spawn_x;
    wire signed [19:0] spawn_y_data=(i_pattern_phase==3'd4)?card2_spawn_y_q:w_spawn_y;
    wire signed [17:0] spawn_vx_data=(i_pattern_phase==3'd4)?card2_spawn_vx_q:w_spawn_vx;
    wire signed [17:0] spawn_vy_data=(i_pattern_phase==3'd4)?card2_spawn_vy_q:w_spawn_vy;
    wire signed [16:0] spawn_dir_x_data=(i_pattern_phase==3'd4)?card2_spawn_dir_x_q:store_dir_x;
    wire signed [16:0] spawn_dir_y_data=(i_pattern_phase==3'd4)?card2_spawn_dir_y_q:store_dir_y;
    wire [146:0] store_data = store_spawn ?
        {spawn_x_data,spawn_y_data,spawn_vx_data,spawn_vy_data,w_spawn_mode,ACCEL_FRAMES,spawn_dir_x_data,spawn_dir_y_data,17'd16384,10'd0} :
        (state == S_MOVE_POS ?
         {boss1_move_next_x,boss1_move_next_y,{11'd0,boss1_step_x_q[6:0]},{11'd0,boss1_step_y_q[6:0]},b_mode,b_accel_left,b_dir_x,b_dir_y,next_speed,next_age} :
         {next_x,next_y,next_vx,next_vy,next_mode,next_accel,next_dir_x,next_dir_y,next_speed,next_age});
    wire accept_store = i_rst_n && !i_clear && i_pattern_phase == r_phase;
    wire graze_store_spawn=accept_store && store_spawn;
    wire graze_store_tick=accept_store && graze_pending;
    wire [PTR_WIDTH-1:0] graze_store_addr=graze_store_spawn ? spawn_ptr : graze_index_q;
    always @(posedge i_clk_25M) begin
        if (graze_store_spawn || graze_store_tick) begin
            graze_clock[graze_store_addr] <= graze_store_spawn ? 7'd0 :
                (graze_award ? 7'd1 : graze_count+1'b1);
            graze_duration[graze_store_addr] <= graze_store_spawn ? 6'd0 :
                (graze_time<45 ? graze_time+1'b1 : graze_time);
        end
    end
    reg store_pending;
    reg [PTR_WIDTH-1:0] store_addr_q;
    reg [146:0] store_data_q;
    always @(posedge i_clk_25M) begin
        store_pending <= accept_store && (store_spawn || store_update);
        if (store_spawn || store_update) begin
            store_addr_q <= store_addr;
            store_data_q <= store_data;
        end
    end

    // Separate the synchronous RAM ports from the spawn and update arithmetic.
    // S_FETCH drains a pending write before S_READ can fetch that same slot.
    genvar store_lane;
    generate for (store_lane=0; store_lane<5; store_lane=store_lane+1) begin : bullet_ram_lane
        localparam BASE = 32*store_lane;
        localparam WIDTH = store_lane==4 ? 19 : 32;
        (* ram_style = "block" *) reg [WIDTH-1:0] memory [0:N_BULLETS-1];
        reg [WIDTH-1:0] read_data;
        always @(posedge i_clk_25M) begin
            if (store_pending && accept_store)
                memory[store_addr_q] <= store_data_q[BASE +: WIDTH];
            if (state==S_READ) read_data <= memory[ptr];
        end
        assign bullet_q[BASE +: WIDTH] = read_data;
    end endgenerate
    always @(posedge i_clk_25M) begin
        if (!i_rst_n) begin
            state <= S_IDLE;
            ptr <= 0; spawn_ptr <= 0; spawn_scan_cnt <= 0;
            spawn_cnt <= 0; spawn_total <= 0; spawn_timer <= 0;
            pattern_timer <= 0; r_phase <= 0; qed_point_idx <= 0; spawn_qed_point <= 0;
            spawn_wave <= 0; fire_wave <= 0; px_cnt <= 0;
            card2_mask <= 0; card2_x <= 0; card2_y <= 0; card2_side <= 0; card2_rng <= 16'hace1;
            boss3_delay <= 8'd143; boss3_ring <= 0; boss3_ring_count <= 5;
            boss3_angle <= 37; boss3_spawn_angle <= 0; boss3_rng <= 37;
            b_act <= 0; b_grazed <= 0; b_freezable <= 0; b_bounced <= 0;
            graze_pending <= 0;
            o_hit_event <= 0; o_graze_event <= 0;
        end else begin
            o_graze_event <= 0;

            // 清屏和阶段切换同时取消活动子弹及待处理的发弹批次。
            if (i_clear || i_pattern_phase != r_phase) begin
                state <= S_IDLE;
                ptr <= 0; spawn_ptr <= 0; spawn_scan_cnt <= 0;
                spawn_cnt <= 0; spawn_total <= 0; spawn_timer <= 0;
                pattern_timer <= 0; r_phase <= i_pattern_phase; qed_point_idx <= 0; spawn_qed_point <= 0;
                spawn_wave <= 0; fire_wave <= 0; px_cnt <= 0;
                card2_mask <= 0; card2_x <= 0; card2_y <= 0; card2_side <= 0; card2_rng <= card2_seed_clock;
                boss3_delay <= 8'd143; boss3_ring <= 0; boss3_ring_count <= 5;
                boss3_angle <= 37; boss3_spawn_angle <= 0; boss3_rng <= 37;
                b_act <= 0; b_grazed <= 0; b_freezable <= 0; b_bounced <= 0;
                o_hit_event <= 0; o_graze_event <= 0;
            end else begin
                case(state)
                S_IDLE: begin
                    if (i_frame_pulse) begin
                        state <= (i_pattern_phase==3'd4)?S_CARD2_PREP:S_SPAWN; ptr <= 0;
                        spawn_scan_cnt <= 0;
                        spawn_cnt <= w_spawn_count;
                        spawn_total <= w_spawn_count;
                        spawn_timer <= pattern_timer;
                        spawn_qed_point <= qed_point_idx;
                        card2_mask <= i_card2_scatter_valid;
                        card2_x <= i_card2_scatter_x; card2_y <= i_card2_scatter_y;
                        card2_side <= i_card2_scatter_side;

                        if (i_fire_en && i_pattern_phase == 3'd5) begin
                            if (boss3_delay != 0) begin
                                boss3_delay <= boss3_delay - 1'b1;
                            end else begin
                                boss3_spawn_angle <= boss3_angle;
                                if (boss3_ring < 3) begin
                                    boss3_angle <= boss3_rng >= 100 ? boss3_rng - 100 : boss3_rng;
                                    boss3_rng <= {boss3_rng[5:0], boss3_rng[6] ^ boss3_rng[5]};
                                end else begin
                                    boss3_angle <= boss3_angle == 99 ? 0 : boss3_angle + 1'b1;
                                end
                                if (boss3_ring + 1'b1 == boss3_ring_count) begin
                                    boss3_ring <= 0;
                                    boss3_delay <= 8'd189;
                                    if (boss3_ring_count < 10) boss3_ring_count <= boss3_ring_count + 1'b1;
                                end else begin
                                    boss3_ring <= boss3_ring + 1'b1;
                                    boss3_delay <= 8'd9;
                                end
                            end
                        end

                        if (w_spawn_count != 0) begin
                            spawn_wave <= fire_wave;
                            fire_wave <= fire_wave + 1'b1;
                            if (i_pattern_phase == 3'd6)
                                qed_point_idx <= (qed_point_idx == 3'd6) ? 3'd0 : qed_point_idx + 1'b1;
                        end

                        if (i_fire_en) begin
                            if (pattern_timer >= phase_last_timer(i_pattern_phase))
                                pattern_timer <= 0;
                            else
                                pattern_timer <= pattern_timer + 1'b1;
                        end

                        o_hit_event <= 0; o_graze_event <= 0;
                    end
                end

                S_CARD2_PREP: begin
                    card2_spawn_x_q <= w_spawn_x; card2_spawn_y_q <= w_spawn_y;
                    card2_spawn_vx_q <= w_spawn_vx; card2_spawn_vy_q <= w_spawn_vy;
                    card2_spawn_dir_x_q <= card2_ux[16:0];
                    card2_spawn_dir_y_q <= card2_uy[16:0];
                    state <= S_SPAWN;
                end

                S_SPAWN: begin
                    if (spawn_cnt > 0) begin
                        if (!b_act[spawn_ptr]) begin
                            b_act[spawn_ptr] <= 1'b1;
                            b_grazed[spawn_ptr] <= 1'b0;
                            b_freezable[spawn_ptr] <= w_spawn_freezable;
                            b_bounced[spawn_ptr] <= 1'b0;
                            if(i_pattern_phase == 3'd4) card2_rng <= card2_next_rng;
                            b_turn_reverse[spawn_ptr] <= spawn_wave[0];

                            spawn_ptr <= spawn_ptr + 1'b1;
                            spawn_cnt <= spawn_cnt - 1'b1;
                            spawn_scan_cnt <= 0;
                            if (i_pattern_phase==3'd4 && spawn_cnt>1) state <= S_CARD2_PREP;
                        end else if (spawn_scan_cnt == N_BULLETS-1) begin
                            spawn_cnt <= 0;
                            spawn_scan_cnt <= 0;
                        end else begin
                            spawn_ptr <= spawn_ptr + 1'b1;
                            spawn_scan_cnt <= spawn_scan_cnt + 1'b1;
                        end
                    end else begin
                        state <= S_FETCH; fetch_pass <= S_UPDATE; ptr <= 0; px_cnt <= 0; spawn_scan_cnt <= 0;
                    end
                end

                S_FETCH: state <= S_READ;
                S_READ: state <= fetch_pass;
                S_UPDATE: begin
                    // Separate the vector/velocity multiply from coordinate addition.
                    if (b_act[ptr] && i_pattern_phase == 3'd1) begin
                        boss1_step_speed_q <= boss1_step_speed;
                        state <= S_MOVE_DIR;
                    end else begin
                    if (b_act[ptr]) begin
                        if (i_pattern_phase == 3'd4) begin
                            if (b_age >= 8 && circle_hit && !i_player_inv) begin
                                o_hit_event <= 1'b1;
                                b_act[ptr] <= 1'b0;
                            end else if (b_age >= 8 && circle_graze) begin
                                record_bullet_graze(ptr);
                            end
                            if (int_x < 24 || int_x > 424 || int_y < 8 || int_y > 470) b_act[ptr] <= 1'b0;
                        end else if (i_pattern_phase == 3'd3) begin
                            if (b_age >= 8 && circle_hit && !i_player_inv) begin
                                o_hit_event <= 1'b1;
                                b_act[ptr] <= 1'b0;
                            end else if (b_age >= 8 && circle_graze) begin
                                record_bullet_graze(ptr);
                            end
                            // Retain bullets during the initial delay, then reclaim off-screen slots.
                            if (b_age >= 10'd30 && (int_x < 24 || int_x > 424 || int_y < -56 || int_y > 470))
                                b_act[ptr] <= 1'b0;
                        end else if (b_mode != MODE_FREEZE) begin
                            if (b_age >= 8 && circle_hit && !i_player_inv) begin
                                o_hit_event <= 1'b1;
                                b_act[ptr] <= 1'b0;
                            end else if (b_age >= 8 && circle_graze) begin
                                record_bullet_graze(ptr);
                            end

                            if (b_mode == MODE_BOUNCE) begin
                                if ((bounce_x || bounce_y) && !b_bounced[ptr]) begin
                                    b_bounced[ptr] <= 1'b1;
                                end

                                if (int_y > 470 || int_x < 8 || int_x > 440)
                                    b_act[ptr] <= 1'b0;
                            end else begin
                                if (int_x < 24 || int_x > 424 || int_y < 8 || int_y > 470)
                                    b_act[ptr] <= 1'b0;
                            end
                        end
                    end
                    if (ptr == N_BULLETS-1) begin state <= S_FETCH; fetch_pass <= S_DRAW; ptr <= 0; px_cnt <= 0; end
                    else begin ptr <= ptr + 1'b1; fetch_pass <= state; state <= S_FETCH; end
                    end
                end

                S_MOVE_DIR: begin
                    boss1_step_x_q <= boss1_step_x_next;
                    boss1_step_y_q <= boss1_step_y_next;
                    state <= S_MOVE_POS;
                end

                S_MOVE_POS: begin
                    boss1_next_x_q <= boss1_move_next_x;
                    boss1_next_y_q <= boss1_move_next_y;
                    state <= S_CHECK;
                end

                S_CHECK: begin
                    // b_age and ptr still refer to the bullet captured in S_UPDATE.
                    if (b_age >= 8 && !i_player_inv && boss1_circle_hit) begin
                        o_hit_event <= 1'b1;
                        b_act[ptr] <= 1'b0;
                    end
                    if (b_age >= 8 && boss1_circle_graze) begin
                        record_bullet_graze(ptr);
                    end
                    if (b_age >= 5 && (boss1_next_x_q <= 20'sd1536 || boss1_next_x_q >= 20'sd27136 ||
                                       boss1_next_y_q <= -20'sd3584 || boss1_next_y_q >= 20'sd30208))
                        b_act[ptr] <= 1'b0;
                    if (ptr == N_BULLETS-1) begin state <= S_FETCH; fetch_pass <= S_DRAW; ptr <= 0; px_cnt <= 0; end
                    else begin ptr <= ptr + 1'b1; fetch_pass <= S_UPDATE; state <= S_FETCH; end
                end

                S_DRAW: begin
                    if (b_act[ptr]) begin
                        if (px_cnt == (large_stamp ? 8'd255 : 8'd15)) begin
                            px_cnt <= 0;
                            if (ptr == N_BULLETS-1) begin state <= S_IDLE; ptr <= 0; end
                            else begin ptr <= ptr + 1'b1; fetch_pass <= state; state <= S_FETCH; end
                        end else px_cnt <= px_cnt + 1'b1;
                    end else begin
                        if (ptr == N_BULLETS-1) begin state <= S_IDLE; ptr <= 0; end
                        else begin ptr <= ptr + 1'b1; fetch_pass <= state; state <= S_FETCH; end
                    end
                end
                endcase
            end
        end
    end
endmodule
