`timescale 1ns/1ps
// Adapted from local FPGA-Touhou technical document, section 5.2.
module touhou_core #(
    // Zero leaves the laser unassigned; 1..6 selects its firing phase.
    parameter [2:0] LASER_PHASE = 3'd0
)(
 input wire pixel_clk, reset_n,
 input wire [9:0] scan_x, scan_y,
 input wire scan_en, scan_vs,
 input wire i_btn_up,i_btn_down,i_btn_left,i_btn_right,i_btn_start,i_btn_slow,
 output wire [11:0] vga_data_pin
);
 wire w_clk_25M=pixel_clk;
 wire w_rst_n=reset_n;
 wire [9:0] w_cur_x=scan_x, w_cur_y=scan_y;
 wire w_video_en=scan_en;
 wire vga_vs_pin=scan_vs;
 wire i_sw_shoot=1'b1, i_sw_slow=i_btn_slow, i_sw_invincible=1'b0;
    reg r_vs_d0, r_vs_d1;
    always @(posedge w_clk_25M)
      if (!w_rst_n) {r_vs_d1,r_vs_d0} <= 0;
      else {r_vs_d1,r_vs_d0} <= {r_vs_d0,vga_vs_pin};
    // Game logic follows the incoming frame sync and stops while paused.
    reg r_pause;
    wire w_frame_pulse = (r_vs_d0 && !r_vs_d1) && !r_pause;

    reg r_start_d0, r_start_d1;
    always @(posedge w_clk_25M) begin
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
    always @(posedge w_clk_25M) begin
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
    always @(posedge w_clk_25M) begin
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
    // pl00.sht: focus 2.0 px/frame, diagonal 1.4142; truncate to Q7.
    reg [6:0] r_player_fx, r_player_fy;
    wire w_move_x = i_btn_left ^ i_btn_right;
    wire w_move_y = i_btn_up ^ i_btn_down;
    wire [9:0] w_move_q7 = i_sw_slow ? ((w_move_x && w_move_y) ? 10'd181 : 10'd256) : 10'd512;
    wire signed [18:0] w_x_q7 = $signed({2'b00, r_player_x, r_player_fx});
    wire signed [18:0] w_y_q7 = $signed({2'b00, r_player_y, r_player_fy});
    wire signed [18:0] w_move_signed = $signed({9'b0, w_move_q7});
    wire signed [18:0] w_next_x = w_x_q7 + (w_move_x ? (i_btn_right ? w_move_signed : -w_move_signed) : 19'sd0);
    wire signed [18:0] w_next_y = w_y_q7 + (w_move_y ? (i_btn_down ? w_move_signed : -w_move_signed) : 19'sd0);
    wire w_player_invincible = (r_inv_cnt > 0) || i_sw_invincible;
    wire w_hit_pulse;
    wire w_bullet_hit_pulse;

    reg r_hit_flag;
    always @(posedge w_clk_25M) begin
        if (!w_rst_n) r_hit_flag <= 0;
        else if (w_start_edge && game_state != ST_PLAY) r_hit_flag <= 0;
        else if (w_hit_pulse) r_hit_flag <= 1;
        else if (w_frame_pulse) r_hit_flag <= 0;
    end

    reg [9:0] r_boss_hp;
    reg [2:0] r_boss_phase;
    // Independent settings for nonspell 1, spell 1, nonspell 2, spell 2,
    // nonspell 3 and spell 3. Times are in seconds at 60 frames per second.
    localparam [9:0] PHASE_HP_1 = 100, PHASE_HP_2 = 100, PHASE_HP_3 = 100,
                     PHASE_HP_4 = 100, PHASE_HP_5 = 100, PHASE_HP_6 = 100;
    localparam [6:0] PHASE_TIME_1 = 30, PHASE_TIME_2 = 30, PHASE_TIME_3 = 30,
                     PHASE_TIME_4 = 40, PHASE_TIME_5 = 30, PHASE_TIME_6 = 99;
    reg [6:0] r_phase_seconds;
    reg [5:0] r_phase_frame;
    function [9:0] phase_hp;
        input [2:0] phase;
        begin
            case (phase)
                1: phase_hp = PHASE_HP_1; 2: phase_hp = PHASE_HP_2;
                3: phase_hp = PHASE_HP_3; 4: phase_hp = PHASE_HP_4;
                5: phase_hp = PHASE_HP_5; 6: phase_hp = PHASE_HP_6;
                default: phase_hp = PHASE_HP_1;
            endcase
        end
    endfunction
    function [6:0] phase_time;
        input [2:0] phase;
        begin
            case (phase)
                1: phase_time = PHASE_TIME_1; 2: phase_time = PHASE_TIME_2;
                3: phase_time = PHASE_TIME_3; 4: phase_time = PHASE_TIME_4;
                5: phase_time = PHASE_TIME_5; 6: phase_time = PHASE_TIME_6;
                default: phase_time = PHASE_TIME_1;
            endcase
        end
    endfunction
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
    wire w_card2_emit_aimed, w_card2_emit_cross;
    reg [2:0] r_motion_phase;
    reg [6:0] r_card1_entry_age;
    reg [7:0] r_card2_move_wait;
    reg r_card2_move_pending;
    wire [9:0] w_card2_boss_x, w_card2_boss_y;
    wire w_card2_boss_moving, w_card2_boss_right;
    wire w_card2_steer_start = w_frame_pulse && r_card2_move_pending && r_card2_move_wait == 1;
    reg r_card2_aim_event, r_card2_cross_event;
    always @(posedge w_clk_25M) begin
        if (!w_rst_n || r_boss_phase != 3'd4) begin
            r_card2_aim_event <= 0; r_card2_cross_event <= 0;
        end else begin
            if (w_card2_emit_aimed) r_card2_aim_event <= 1;
            else if (w_frame_pulse) r_card2_aim_event <= 0;
            if (w_card2_emit_cross) r_card2_cross_event <= 1;
            else if (w_frame_pulse) r_card2_cross_event <= 0;
        end
    end
    reg [9:0] r_card1_start_x, r_card1_start_y;
    wire [6:0] card1_remain=60-r_card1_entry_age;
    wire [13:0] card1_remain_sq=card1_remain*card1_remain;
    wire signed [11:0] card1_delta_x=$signed({1'b0,r_card1_start_x})-12'sd196;
    wire signed [11:0] card1_delta_y=$signed({1'b0,r_card1_start_y})-12'sd107;
    reg signed [27:0] card1_weighted_x_q,card1_weighted_y_q;
    reg signed [27:0] card1_quotient_x_q,card1_quotient_y_q;
    reg signed [27:0] card1_position_x_q,card1_position_y_q;
    wire signed [11:0] card1_entry_delta_x=$signed({1'b0,r_boss_x})-12'sd196;
    wire signed [11:0] card1_entry_delta_y=$signed({1'b0,r_boss_y})-12'sd107;
    reg signed [27:0] card1_entry_weighted_x_q,card1_entry_weighted_y_q;
    reg signed [27:0] card1_entry_quotient_x_q,card1_entry_quotient_y_q;
    reg signed [27:0] card1_entry_position_x_q,card1_entry_position_y_q;
    function signed [27:0] card1_div3600; input signed [27:0] value;
        reg [27:0] magnitude;
        reg [50:0] reciprocal_product;
        reg [16:0] quotient;
        begin
            magnitude=value[27] ? -value : value;
            reciprocal_product={23'd0,magnitude}*51'd4772186;
            quotient=reciprocal_product[50:34];
            card1_div3600=value[27] ? -$signed({11'd0,quotient}) : $signed({11'd0,quotient});
        end
    endfunction
    always @(posedge w_clk_25M) begin
        card1_weighted_x_q <= $signed(card1_delta_x)*$signed({1'b0,card1_remain_sq});
        card1_weighted_y_q <= $signed(card1_delta_y)*$signed({1'b0,card1_remain_sq});
        card1_quotient_x_q <= card1_div3600(card1_weighted_x_q);
        card1_quotient_y_q <= card1_div3600(card1_weighted_y_q);
        card1_position_x_q <= 28'sd196 + card1_quotient_x_q;
        card1_position_y_q <= 28'sd107 + card1_quotient_y_q;
        card1_entry_weighted_x_q <= card1_entry_delta_x*28'sd3481;
        card1_entry_weighted_y_q <= card1_entry_delta_y*28'sd3481;
        card1_entry_quotient_x_q <= card1_div3600(card1_entry_weighted_x_q);
        card1_entry_quotient_y_q <= card1_div3600(card1_entry_weighted_y_q);
        card1_entry_position_x_q <= 28'sd196 + card1_entry_quotient_x_q;
        card1_entry_position_y_q <= 28'sd107 + card1_entry_quotient_y_q;
    end
    reg [15:0] r_phase1_rng;
    boss2_spell_motion u_card2_boss_motion(
        .clk(w_clk_25M), .reset_n(w_rst_n),
        .enable(game_state == ST_PLAY && r_boss_hp != 0 && r_boss_phase == 3'd4 && r_card1_entry_age >= 60),
        .frame_pulse(w_frame_pulse), .start_move(w_card2_steer_start), .seed(r_phase1_rng),
        .initial_x(r_boss_x), .initial_y(r_boss_y), .player_x(r_player_x+10'd14),
        .x(w_card2_boss_x), .y(w_card2_boss_y), .moving(w_card2_boss_moving),
        .direction_right(w_card2_boss_right), .rng_state());
    wire w_boss_move_left  = (game_state == ST_PLAY) && r_boss_move_active && !r_boss_dir_right;
    wire w_boss_move_right = (game_state == ST_PLAY) && r_boss_move_active && r_boss_dir_right;
    wire [9:0] w_boss1_x,w_boss1_y;
    wire w_boss1_moving,w_boss1_right;
    wire [15:0] w_boss1_rng;
    always @(posedge w_clk_25M) begin
        if (!w_rst_n) r_phase1_rng <= 16'h1;
        else if (game_state == ST_PLAY && r_boss_phase == 3'd1)
            r_phase1_rng <= w_boss1_rng;
    end
    boss1_motion u_boss1_motion(.clk(w_clk_25M),.reset_n(w_rst_n),
        .enable(game_state == ST_PLAY && r_boss_hp != 0 && r_boss_phase == 3'd1),
        .frame_pulse(w_frame_pulse),.initial_x(BOSS_X_INIT),.initial_y(BOSS_Y_INIT),
        .player_x(r_player_x+10'd14),.x(w_boss1_x),.y(w_boss1_y),
        .moving(w_boss1_moving),.direction_right(w_boss1_right),.rng_state(w_boss1_rng));
    wire [9:0] w_boss_center_x = r_boss_x + 10'd28;
    wire [9:0] w_boss_center_y = r_boss_y + 10'd37;

    localparam P_BULLET_NUM = 8;
    localparam P_SHOOT_PERIOD = 8;
    localparam P_BULLET_SPEED = 8;

    reg [9:0] p_bul_x[0:P_BULLET_NUM-1];
    reg [9:0] p_bul_y[0:P_BULLET_NUM-1];
    reg [P_BULLET_NUM-1:0] p_bul_act;
    wire [P_BULLET_NUM-1:0] w_boss_hit_slots;
    genvar hit_slot;
    generate for (hit_slot = 0; hit_slot < P_BULLET_NUM; hit_slot = hit_slot + 1) begin : g_boss_hit
        assign w_boss_hit_slots[hit_slot] = p_bul_act[hit_slot] &&
            p_bul_y[hit_slot] > 16 + P_BULLET_SPEED &&
            p_bul_x[hit_slot] + 10'd4 > r_boss_x && p_bul_x[hit_slot] < r_boss_x + BOSS_W &&
            p_bul_y[hit_slot] + 10'd8 > r_boss_y + 10'd17 && p_bul_y[hit_slot] < r_boss_y + BOSS_H;
    end endgenerate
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

    always @(posedge w_clk_25M) begin
        if (!w_rst_n) begin
            r_player_x <= 208; r_player_y <= 400; r_player_fx <= 0; r_player_fy <= 0; r_inv_cnt <= 0;
            r_boss_hp <= PHASE_HP_1; r_phase_seconds <= PHASE_TIME_1; r_phase_frame <= 0; p_bul_act <= 0; p_ptr <= 0; r_p_fire_cd <= 0;
            r_boss_x <= BOSS_X_INIT; r_boss_y <= BOSS_Y_INIT;
            r_boss_dir_right <= 1'b1; r_boss_dir_down <= 1'b1;
            r_boss_move_active <= 1'b0; r_boss_move_timer <= BOSS_WAIT_FRAMES;
            r_boss_phase <= 3'd1; r_angle_step <= 16'sd1500;
            r_motion_phase <= 0; r_card2_move_wait <= 0; r_card2_move_pending <= 0; r_card1_entry_age <= 0; r_card1_start_x <= BOSS_X_INIT; r_card1_start_y <= BOSS_Y_INIT;
            game_state <= ST_START; r_lives <= 3;
        end else if (w_start_edge && game_state != ST_PLAY) begin
            r_player_x <= 208; r_player_y <= 400; r_player_fx <= 0; r_player_fy <= 0; r_inv_cnt <= 0;
            r_boss_hp <= PHASE_HP_1; r_phase_seconds <= PHASE_TIME_1; r_phase_frame <= 0; p_bul_act <= 0; p_ptr <= 0; r_p_fire_cd <= 0;
            r_boss_x <= BOSS_X_INIT; r_boss_y <= BOSS_Y_INIT;
            r_boss_dir_right <= 1'b1; r_boss_dir_down <= 1'b1;
            r_boss_move_active <= 1'b0; r_boss_move_timer <= BOSS_WAIT_FRAMES;
            r_boss_phase <= 3'd1; r_angle_step <= 16'sd1500;
            r_motion_phase <= 0; r_card2_move_wait <= 0; r_card2_move_pending <= 0; r_card1_entry_age <= 0; r_card1_start_x <= BOSS_X_INIT; r_card1_start_y <= BOSS_Y_INIT;
            game_state <= ST_PLAY; r_lives <= 3;
        end else if (w_frame_pulse) begin
            if (game_state == ST_PLAY) begin
                r_motion_phase <= r_boss_phase;
                if (r_hit_flag && !w_player_invincible) begin
                    if (r_lives > 1) begin
                        r_lives <= r_lives - 1;
                        r_player_x <= 208; r_player_y <= 400; r_player_fx <= 0; r_player_fy <= 0; r_inv_cnt <= 120;
                    end else begin
                        r_lives <= 0;
                        game_state <= ST_GAME_OVER;
                    end
                end else begin
                    if (r_inv_cnt > 0) r_inv_cnt <= r_inv_cnt - 1;

                    if (w_next_x < 19'sd4096) begin r_player_x <= 32; r_player_fx <= 0; end
                    else if (w_next_x > 19'sd49664) begin r_player_x <= 388; r_player_fx <= 0; end
                    else begin r_player_x <= w_next_x[16:7]; r_player_fx <= w_next_x[6:0]; end
                    if (w_next_y < 19'sd2048) begin r_player_y <= 16; r_player_fy <= 0; end
                    else if (w_next_y > 19'sd53504) begin r_player_y <= 418; r_player_fy <= 0; end
                    else begin r_player_y <= w_next_y[16:7]; r_player_fy <= w_next_y[6:0]; end

                end

                // Spell 2 enters at (0,128), then steers after each seed attack.
                if (r_boss_hp > 0) begin
                    if (r_boss_phase == 3'd1) begin
                        r_boss_x <= w_boss1_x;
                        r_boss_y <= w_boss1_y;
                        r_boss_move_active <= w_boss1_moving;
                        r_boss_dir_right <= w_boss1_right;
                        r_boss_move_timer <= BOSS_WAIT_FRAMES;
                    end else if (r_boss_phase == 3'd2 || r_boss_phase == 3'd6) begin
                        // BossCard1 and BossCard7 ins_401(60,4,0,128): ease to field centre.
                        r_boss_move_timer <= BOSS_WAIT_FRAMES;
                        if (r_motion_phase != r_boss_phase) begin
                            r_card1_start_x <= r_boss_x; r_card1_start_y <= r_boss_y;
                            r_card1_entry_age <= 1;
                            r_boss_move_active <= (r_boss_x != 196 || r_boss_y != 107);
                            r_boss_dir_right <= r_boss_x < 196;
                            r_boss_x <= card1_entry_position_x_q[9:0];
                            r_boss_y <= card1_entry_position_y_q[9:0];
                        end else if (r_card1_entry_age < 60) begin
                            r_card1_entry_age <= r_card1_entry_age + 1'b1;
                            r_boss_x <= card1_position_x_q[9:0];
                            r_boss_y <= card1_position_y_q[9:0];
                        end else begin r_boss_x <= 10'd196; r_boss_y <= 10'd107; r_boss_move_active<=0; end
                    end else if (r_boss_phase == 3'd4) begin
                        r_boss_move_timer <= BOSS_WAIT_FRAMES;
                        if (r_motion_phase != 3'd4) begin
                            r_card1_start_x <= r_boss_x; r_card1_start_y <= r_boss_y;
                            r_card1_entry_age <= 1;
                            r_card2_move_wait <= 0; r_card2_move_pending <= 0;
                            r_boss_move_active <= (r_boss_x != 196 || r_boss_y != 107);
                            r_boss_dir_right <= r_boss_x < 196;
                            r_boss_x <= card1_entry_position_x_q[9:0];
                            r_boss_y <= card1_entry_position_y_q[9:0];
                        end else if (r_card1_entry_age < 60) begin
                            r_card1_entry_age <= r_card1_entry_age + 1'b1;
                            r_boss_x <= card1_position_x_q[9:0];
                            r_boss_y <= card1_position_y_q[9:0];
                        end else begin
                            r_boss_x <= w_card2_boss_x;
                            r_boss_y <= w_card2_boss_y;
                            r_boss_move_active <= w_card2_boss_moving;
                            r_boss_dir_right <= w_card2_boss_right;
                            if (r_card2_aim_event || r_card2_cross_event) begin
                                r_card2_move_wait <= r_card2_cross_event ? 8'd189 : 8'd159;
                                r_card2_move_pending <= 1;
                            end else if (r_card2_move_pending && r_card2_move_wait > 1)
                                r_card2_move_wait <= r_card2_move_wait - 1'b1;
                            else if (w_card2_steer_start) begin
                                r_card2_move_wait <= 0;
                                r_card2_move_pending <= 0;
                            end
                        end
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

                // HP depletion or timeout advances exactly one phase. Reloads
                // take priority over any projectile hit on the transition frame.
                if (r_boss_hp == 0 || (r_boss_hp == 1 && |w_boss_hit_slots) ||
                    (r_phase_seconds == 1 && r_phase_frame == 59)) begin
                    if (r_boss_phase == 6) begin
                        r_boss_hp <= 0;
                        r_phase_seconds <= 0;
                        if (!(r_hit_flag && !w_player_invincible && r_lives <= 1))
                            game_state <= ST_VICTORY;
                    end else begin
                        r_boss_phase <= r_boss_phase + 1'b1;
                        r_boss_hp <= phase_hp(r_boss_phase + 1'b1);
                        r_phase_seconds <= phase_time(r_boss_phase + 1'b1);
                        r_phase_frame <= 0;
                        p_bul_act <= 0;
                    end
                end else if (r_phase_frame == 59) begin
                    r_phase_frame <= 0;
                    r_phase_seconds <= r_phase_seconds - 1'b1;
                end else begin
                    r_phase_frame <= r_phase_frame + 1'b1;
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
    always @(posedge w_clk_25M) begin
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

    // Repeat the TH11 Extra texture across the playfield without black gaps.
    wire [9:0] x_rel = (w_cur_x >= 32) ? (w_cur_x - 32) : 10'd0;
    wire [7:0] r_bg_x = x_rel[7:0];
    wire r_bg_black = 1'b0;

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

    // TH15 panel: 92x224 indexed image, sampled at 2x scale.
    wire [9:0] ui_rel_x = (w_cur_x >= 436) ? w_cur_x - 436 : 0;
    wire [9:0] ui_rel_y = (w_cur_y >= 16) ? w_cur_y - 16 : 0;
    reg [14:0] r_ui_rom_addr;
    always @(posedge w_clk_25M) r_ui_rom_addr <= {ui_rel_y[8:1], ui_rel_x[7:1]};
    wire [3:0] w_ui_pixel_index;
    ui_rom u_ui (.clka(w_clk_25M), .addra(r_ui_rom_addr), .douta(w_ui_pixel_index));
    reg [3:0] r_ui_pixel_index_d1;
    always @(posedge w_clk_25M) r_ui_pixel_index_d1 <= w_ui_pixel_index;
    reg [11:0] w_ui_pixel_rgb;
    always @(*) begin
        case (r_ui_pixel_index_d1)
            4'h0: w_ui_pixel_rgb = 12'hedb;
            4'h1: w_ui_pixel_rgb = 12'heb7;
            4'h2: w_ui_pixel_rgb = 12'heb5;
            4'h3: w_ui_pixel_rgb = 12'hbab;
            4'h4: w_ui_pixel_rgb = 12'hc9a;
            4'h5: w_ui_pixel_rgb = 12'hd7b;
            4'h6: w_ui_pixel_rgb = 12'h989;
            4'h7: w_ui_pixel_rgb = 12'h978;
            4'h8: w_ui_pixel_rgb = 12'hf6a;
            4'h9: w_ui_pixel_rgb = 12'ha68;
            4'ha: w_ui_pixel_rgb = 12'hb49;
            4'hb: w_ui_pixel_rgb = 12'ha38;
            4'hc: w_ui_pixel_rgb = 12'h757;
            4'hd: w_ui_pixel_rgb = 12'h735;
            4'he: w_ui_pixel_rgb = 12'h813;
            4'hf: w_ui_pixel_rgb = 12'h613;
            default: w_ui_pixel_rgb = 12'h000;
        endcase
    end

    // ==========================================
    // 6.2 16 色硬件调色板译码器
    // ==========================================
    reg [3:0]  r_bg_pixel_index_d1; // 暂存 1 拍背景显存索引值，用于流水线对齐控制
    reg [11:0] w_bg_pixel_rgb;

    always @(*) begin
        case (r_bg_pixel_index_d1)
            4'h0: w_bg_pixel_rgb = 12'h777;
            4'h1: w_bg_pixel_rgb = 12'h666;
            4'h2: w_bg_pixel_rgb = 12'h555;
            4'h3: w_bg_pixel_rgb = 12'h444;
            4'h4: w_bg_pixel_rgb = 12'h444;
            4'h5: w_bg_pixel_rgb = 12'h444;
            4'h6: w_bg_pixel_rgb = 12'h333;
            4'h7: w_bg_pixel_rgb = 12'h333;
            4'h8: w_bg_pixel_rgb = 12'h333;
            4'h9: w_bg_pixel_rgb = 12'h333;
            4'ha: w_bg_pixel_rgb = 12'h222;
            4'hb: w_bg_pixel_rgb = 12'h222;
            4'hc: w_bg_pixel_rgb = 12'h222;
            4'hd: w_bg_pixel_rgb = 12'h111;
            4'he: w_bg_pixel_rgb = 12'h111;
            4'hf: w_bg_pixel_rgb = 12'h000;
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
    always @(posedge w_clk_25M) begin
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
    // Every implemented boss phase has its own GPU pattern.  Restricting this
    // to phases 3..5 silently disabled the existing phase-1 and phase-2 cases.
    wire w_fire_en = (game_state == ST_PLAY) && (r_boss_hp != 0) &&
                     (r_boss_phase >= 3'd1) && (r_boss_phase <= 3'd6) && (r_boss_phase != 3'd2) && (r_boss_phase != 3'd6);
    wire w_ebul_draw, w_ebul_frozen, w_gpu_graze, w_card1_graze, w_card2_graze, w_card7_graze;
    wire w_graze_pulse = w_gpu_graze | w_card1_graze | w_card2_graze | w_card7_graze;
    wire signed [16:0] w_card2_aim_x, w_card2_aim_y;
    wire [5:0] w_card2_scatter_valid;
    wire [119:0] w_card2_scatter_x, w_card2_scatter_y;
    wire [11:0] w_card2_scatter_side;
    wire w_card2_draw, w_card2_hit, w_card2_render_busy;
    wire [11:0] w_card2_color;
    boss_card2_engine u_card2 (
        .clk(w_clk_25M), .reset_n(w_rst_n),
        .enable(game_state == ST_PLAY && r_boss_hp != 0 && r_boss_phase == 3'd4),
        .frame_pulse(w_frame_pulse), .boss_x(w_boss_center_x), .boss_y(w_boss_center_y),
        .player_x(r_player_x), .player_y(r_player_y), .player_fx(r_player_fx),.player_fy(r_player_fy), .scan_x(w_cur_x), .scan_y(w_cur_y),
        .player_invincible(w_player_invincible), .aim_x(w_card2_aim_x), .aim_y(w_card2_aim_y),
        .draw(w_card2_draw), .hit(w_card2_hit), .graze(w_card2_graze), .draw_color(w_card2_color), .scatter_valid(w_card2_scatter_valid),
        .scatter_x(w_card2_scatter_x), .scatter_y(w_card2_scatter_y), .scatter_side(w_card2_scatter_side),
        .render_busy(w_card2_render_busy),.move_start_aimed(w_card2_emit_aimed),.move_start_cross(w_card2_emit_cross)
    );

    // First spell uses its own paired bullet and moving-laser engine.
    wire w_shared_nonspell = w_fire_en && r_boss_phase == 3'd1;
    wire w_gpu_render_idle, w_shared_start, w_gpu_stamp_valid, w_gpu_stamp_highlight;
    wire [8:0] w_gpu_stamp_x, w_gpu_stamp_y;
    wire w_card1_draw,w_card1_hit,w_card1_busy,w_card1_overflow,w_card1_missed;
    wire [11:0] w_card1_color;
    wire [1:0] w_card1_opacity;
    boss_card1_engine u_card1(.clk(w_clk_25M),.reset_n(w_rst_n),
        .enable(game_state == ST_PLAY && r_boss_hp != 0 && r_boss_phase == 3'd2),
        .external_mode(w_shared_nonspell), .external_idle(w_gpu_render_idle),
        .external_pixel_valid(w_gpu_stamp_valid), .external_highlight(w_gpu_stamp_highlight),
        .external_x(w_gpu_stamp_x), .external_y(w_gpu_stamp_y), .external_start(w_shared_start),
        .frame_pulse(w_frame_pulse),.boss_x(w_boss_center_x),.boss_y(w_boss_center_y),
        .player_x(r_player_x),.player_y(r_player_y),.player_fx(r_player_fx),.player_fy(r_player_fy),.scan_x(w_cur_x),.scan_y(w_cur_y),
        .player_invincible(w_player_invincible),.rng_seed(r_phase1_rng),.draw(w_card1_draw),.color(w_card1_color),.opacity(w_card1_opacity),
        .hit(w_card1_hit),.graze(w_card1_graze),.busy(w_card1_busy),.overflow(w_card1_overflow),.missed_frame(w_card1_missed));

    // The optional vertical laser grows, holds, then shrinks.
    localparam [9:0] LASER_MAX_LENGTH = 10'd120;
    localparam [9:0] LASER_LENGTH_STEP = 10'd4;
    localparam [7:0] LASER_PERIOD = 8'd180;
    localparam [5:0] LASER_HOLD_FRAMES = 6'd30;
    localparam [1:0] LASER_IDLE = 0, LASER_GROW = 1, LASER_HOLD = 2, LASER_SHRINK = 3;
    reg [1:0] r_laser_state;
    reg [7:0] r_laser_cooldown;
    reg [5:0] r_laser_hold;
    reg [9:0] r_laser_x, r_laser_y, r_laser_length;
    wire w_laser_enabled = LASER_PHASE != 0 && game_state == ST_PLAY &&
                           r_boss_hp != 0 && r_boss_phase == LASER_PHASE;
    always @(posedge w_clk_25M) begin
        if (!w_rst_n) begin
            r_laser_state <= LASER_IDLE;
            r_laser_cooldown <= 8'd60;
            r_laser_hold <= 0;
            r_laser_x <= 0; r_laser_y <= 0; r_laser_length <= 0;
        end else if (!w_laser_enabled) begin
            r_laser_state <= LASER_IDLE;
            r_laser_cooldown <= 8'd60;
            r_laser_hold <= 0;
            r_laser_length <= 0;
        end else if (w_frame_pulse) begin
            if (r_laser_cooldown != 0)
                r_laser_cooldown <= r_laser_cooldown - 1'b1;
            case (r_laser_state)
                LASER_IDLE: if (r_laser_cooldown == 0) begin
                    r_laser_x <= w_boss_center_x;
                    r_laser_y <= w_boss_center_y;
                    r_laser_length <= 0;
                    r_laser_cooldown <= LASER_PERIOD - 1'b1;
                    r_laser_state <= LASER_GROW;
                end
                LASER_GROW: begin
                    if (r_laser_length + LASER_LENGTH_STEP >= LASER_MAX_LENGTH) begin
                        r_laser_length <= LASER_MAX_LENGTH;
                        r_laser_hold <= LASER_HOLD_FRAMES;
                        r_laser_state <= LASER_HOLD;
                    end else r_laser_length <= r_laser_length + LASER_LENGTH_STEP;
                end
                LASER_HOLD: begin
                    if (r_laser_hold <= 1) begin
                        r_laser_hold <= 0;
                        r_laser_state <= LASER_SHRINK;
                    end else r_laser_hold <= r_laser_hold - 1'b1;
                end
                LASER_SHRINK: begin
                    if (r_laser_length <= LASER_LENGTH_STEP) begin
                        r_laser_length <= 0;
                        r_laser_state <= LASER_IDLE;
                    end else r_laser_length <= r_laser_length - LASER_LENGTH_STEP;
                end
            endcase
        end
    end
    wire w_laser_visible = w_laser_enabled && r_laser_state != LASER_IDLE && r_laser_length != 0;
    wire signed [11:0] laser_pixel_dx = $signed({1'b0, w_cur_x}) - $signed({1'b0, r_laser_x});
    wire [10:0] laser_end_y = {1'b0, r_laser_y} + {1'b0, r_laser_length};
    wire w_laser_draw = w_laser_visible && w_in_play && laser_pixel_dx >= -4 && laser_pixel_dx < 4 &&
                        w_cur_y >= r_laser_y && {1'b0, w_cur_y} < laser_end_y;
    wire signed [11:0] laser_player_dx = $signed({1'b0, r_player_x}) + 12'sd14 - $signed({1'b0, r_laser_x});
    wire [10:0] laser_player_y = {1'b0, r_player_y} + 11'd23;
    wire w_laser_hit = w_frame_pulse && w_laser_visible && !w_player_invincible &&
                       laser_player_dx >= -4 && laser_player_dx < 4 &&
                       laser_player_y >= {1'b0, r_laser_y} && laser_player_y < laser_end_y;
    wire w_card7_hit, w_card7_draw, w_card7_busy, w_card7_overflow, w_card7_missed;
    wire [11:0] w_card7_color;
    boss_card7_engine u_card7(.clk(w_clk_25M),.reset_n(w_rst_n),
        .enable(game_state == ST_PLAY && r_boss_hp != 0 && r_boss_phase == 3'd6),
        .frame_pulse(w_frame_pulse),.boss_x(w_boss_center_x),.boss_y(w_boss_center_y),
        .boss_hp(r_boss_hp),.player_x(r_player_x),.player_y(r_player_y),.player_fx(r_player_fx),.player_fy(r_player_fy),
        .scan_x(w_cur_x),.scan_y(w_cur_y),.player_invincible(w_player_invincible),
        .draw(w_card7_draw),.color(w_card7_color),.hit(w_card7_hit),.graze(w_card7_graze),
        .busy(w_card7_busy),.overflow(w_card7_overflow),.missed_frame(w_card7_missed));
    assign w_hit_pulse = w_bullet_hit_pulse | w_laser_hit | w_card1_hit | w_card2_hit | w_card7_hit;
    // The bullet bitmap is synchronously read; match its one-cycle latency.
    reg r_laser_draw_d0;
    always @(posedge w_clk_25M) r_laser_draw_d0 <= w_laser_draw;

    gpu_bullet_manager #(.N_BULLETS(512)) u_gpu_ebul (
        .i_clk_25M(w_clk_25M),
        .i_rst_n(w_rst_n),
        .i_clear(w_start_edge && game_state != ST_PLAY),
        .i_frame_pulse(w_shared_nonspell ? w_shared_start : w_frame_pulse), .i_cur_x(w_cur_x), .i_cur_y(w_cur_y),
        .i_player_x(r_player_x), .i_player_y(r_player_y), .i_player_fx(r_player_fx), .i_player_fy(r_player_fy), .i_player_inv(w_player_invincible),
        .i_fire_en(w_fire_en), .i_pattern_phase(r_boss_phase), .i_boss_x(w_boss_center_x), .i_boss_y(w_boss_center_y),
        .i_vx_raw(w_cos), .i_vy_raw(w_sin),
        .i_card2_scatter_valid(w_card2_scatter_valid), .i_card2_scatter_x(w_card2_scatter_x),
        .i_card2_scatter_y(w_card2_scatter_y), .i_card2_scatter_side(w_card2_scatter_side),
        .o_aim_x(w_card2_aim_x), .o_aim_y(w_card2_aim_y),
        .o_render_idle(w_gpu_render_idle), .o_stamp_valid(w_gpu_stamp_valid),
        .o_stamp_x(w_gpu_stamp_x), .o_stamp_y(w_gpu_stamp_y), .o_stamp_highlight(w_gpu_stamp_highlight),
        .o_bullet_draw(w_ebul_draw), .o_bullet_frozen(w_ebul_frozen), .o_hit_event(w_bullet_hit_pulse), .o_graze_event(w_gpu_graze)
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

    // Graze events arrive during the serial projectile update, not just at
    // frame sync. Count each event when it occurs.
    always @(posedge w_clk_25M) begin
        if (!w_rst_n || (w_start_edge && game_state != ST_PLAY)) begin
            r_score_bcd <= 0;
            r_graze_bcd <= 0;
        end else if (game_state == ST_PLAY) begin
            if (w_graze_pulse) begin
                r_score_bcd <= bcd_add_8_full(r_score_bcd, 32'h00000500);
                r_graze_bcd <= bcd_add_8_full(r_graze_bcd, 32'h00000001);
            end else if (w_frame_pulse) begin
                if (r_hit_flag && !w_player_invincible) r_score_bcd <= bcd_sub_1000(r_score_bcd);
                else r_score_bcd <= bcd_add_8_full(r_score_bcd, 32'h00000001);
            end
        end
    end


    // ==========================================
    // 9. UI 文字与色块渲染 (物理字模区域)
    // ==========================================
    // 7x9 glyphs sampled from the TH11 ascii.anm texture.
    reg [62:0] font_rom [0:31];
    initial begin
        font_rom[0] = 63'h001071b143820000;
        font_rom[1] = 63'h0010604081870000;
        font_rom[2] = 63'h003070e1c3870000;
        font_rom[3] = 63'h0018706163c30000;
        font_rom[4] = 63'h001830e1c1830000;
        font_rom[5] = 63'h003860e143820000;
        font_rom[6] = 63'h001870e1c3820000;
        font_rom[7] = 63'h0038706081020000;
        font_rom[8] = 63'h001870e1e2c30000;
        font_rom[9] = 63'h001878f1e3820000;
        font_rom[10] = 63'h001870e1c6cf8000;
        font_rom[11] = 63'h047c78e1c3cf0000;
        font_rom[12] = 63'h003c49b363c30000;
        font_rom[13] = 63'h006cf9f3e7cf8000;
        font_rom[14] = 63'h0838d9b363c30000;
        font_rom[15] = 63'h087858e146cd8000;
        font_rom[16] = 63'h007c50e1c3020000;
        font_rom[17] = 63'h107c706081830000;
        font_rom[18] = 63'h007cd1a343860000;
        font_rom[19] = 63'h00fcb9f3e7850000;
        font_rom[20] = 63'h0838204083070000;
        font_rom[21] = 63'h007c78f1c78d0000;
        font_rom[22] = 63'h003060c1a3c78000;
        font_rom[23] = 63'h043c78e1c3060000;
        font_rom[24] = 63'h0000000000000000;
        font_rom[25] = 63'h0000004001020000;
        font_rom[26] = 63'h0078b04187c70000;
        font_rom[27] = 63'h003c78e1e3c70000;
        font_rom[28] = 63'h0838d0e0e6870000;
        font_rom[29] = 63'h007c58e183060000;
        font_rom[30] = 63'h007cb84081870000;
        font_rom[31] = 63'h0000000000000000;
    end

    // BOSS 血量二进制(0~600) -> 十进制百/十/个位 (供 UI 显示, 综合器优化常数除法)
    wire [3:0] hp_h = r_boss_hp / 100;
    wire [3:0] hp_t = (r_boss_hp / 10) % 10;
    wire [3:0] hp_o = r_boss_hp % 10;

    // 1. 分数 UI 区块 (Y:56~75)
    wire w_in_score_area = (w_cur_x >= 464 && w_cur_x < 592 && w_cur_y >= 56 && w_cur_y < 76);
    wire [3:0] ui_digit_idx = (w_cur_x - 464) >> 4;
    wire [3:0] ui_pixel_x   = ((w_cur_x - 464) & 15) >> 1;
    wire [3:0] ui_pixel_y   = (w_cur_y - 56) >> 1;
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
    wire [3:0] boss_pixel_x   = ((w_cur_x - 464) & 15) >> 1;
    wire [3:0] boss_pixel_y   = (w_cur_y - 104) >> 1;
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
    wire [3:0] graze_pixel_x   = ((w_cur_x - 464) & 15) >> 1;
    wire [3:0] graze_pixel_y   = (w_cur_y - 152) >> 1;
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
    wire [3:0] life_pixel_x   = ((w_cur_x - 464) & 15) >> 1;
    wire [3:0] life_pixel_y   = (w_cur_y - 200) >> 1;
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
    wire [3:0] msg_pixel_x   = ((w_cur_x - 152) & 15) >> 1;
    wire [3:0] msg_pixel_y   = (w_cur_y - 220) >> 1;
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

    wire [9:0] timer_x = w_cur_x - 10'd376;
    wire [9:0] timer_y = w_cur_y - 10'd28;
    wire [3:0] timer_digit = timer_x < 16 ? r_phase_seconds / 10 : r_phase_seconds % 10;
    reg [4:0] font_glyph_d1 [0:5];
    reg [2:0] font_x_d1 [0:5];
    reg [3:0] font_y_d1 [0:5];
    reg [5:0] font_window_d1, font_window_d2;
    reg [5:0] font_index_d2 [0:5];
    reg [62:0] font_bits_d2 [0:5];
    reg [2:0] message_tint_d1, message_tint_d2;
    reg boss_zero_d1, boss_zero_d2;
    wire [5:0] font_hit;
    genvar font_layer;
    generate for (font_layer=0; font_layer<6; font_layer=font_layer+1) begin : font_pipeline
        always @(posedge w_clk_25M) begin
            font_bits_d2[font_layer] <= font_rom[font_glyph_d1[font_layer]];
            font_index_d2[font_layer] <= (4'd8-font_y_d1[font_layer])*6'd7 +
                                         (3'd6-font_x_d1[font_layer]);
        end
        assign font_hit[font_layer] = font_window_d2[font_layer] &&
                                       font_bits_d2[font_layer][font_index_d2[font_layer]];
    end endgenerate

    always @(posedge w_clk_25M) begin
        font_glyph_d1[0] <= cur_ui_val;
        font_x_d1[0] <= ui_pixel_x;
        font_y_d1[0] <= ui_pixel_y;
        font_glyph_d1[1] <= cur_life_val;
        font_x_d1[1] <= life_pixel_x;
        font_y_d1[1] <= life_pixel_y;
        font_glyph_d1[2] <= cur_msg_val;
        font_x_d1[2] <= msg_pixel_x;
        font_y_d1[2] <= msg_pixel_y;
        font_glyph_d1[3] <= cur_graze_val;
        font_x_d1[3] <= graze_pixel_x;
        font_y_d1[3] <= graze_pixel_y;
        font_glyph_d1[4] <= cur_boss_val;
        font_x_d1[4] <= boss_pixel_x;
        font_y_d1[4] <= boss_pixel_y;
        font_glyph_d1[5] <= {1'b0,timer_digit};
        font_x_d1[5] <= timer_x[3:1];
        font_y_d1[5] <= timer_y[4:1];
        font_window_d1[0] <= w_in_score_area && ui_pixel_x < 7 && ui_pixel_y < 9;
        font_window_d1[1] <= w_in_life_area && life_pixel_x < 7 && life_pixel_y < 9;
        font_window_d1[2] <= w_in_msg_area && (game_state != ST_PLAY || r_pause) && msg_pixel_x < 7 && msg_pixel_y < 9;
        font_window_d1[3] <= w_in_graze_area && graze_pixel_x < 7 && graze_pixel_y < 9;
        font_window_d1[4] <= w_in_boss_area && boss_pixel_x < 7 && boss_pixel_y < 9;
        font_window_d1[5] <= game_state == ST_PLAY && w_cur_x >= 376 && w_cur_x < 408 &&
                             w_cur_y >= 28 && w_cur_y < 46 && timer_x[3:1] < 7;
        message_tint_d1 <= {game_state==ST_GAME_OVER,game_state==ST_VICTORY,r_pause};
        boss_zero_d1 <= r_boss_hp==0;
        font_window_d2 <= font_window_d1;
        message_tint_d2 <= message_tint_d1;
        boss_zero_d2 <= boss_zero_d1;
    end
    // ==========================================
    // 10. Boss 阶段血条与独立阶段色
    // ==========================================
    // Match the four pixel stages used by HDMI and the other layers.
    reg signed [11:0] ring_dx_d1, ring_dy_d1;
    reg [9:0] ring_max_hp_d1, ring_hp_d1, ring_max_hp_d2, ring_hp_d2;
    reg ring_visible_d1, ring_visible_d2, ring_visible_d3;
    reg r_is_boss_hp_d4;
    wire [11:0] ring_ax = ring_dx_d1 < 0 ? -ring_dx_d1 : ring_dx_d1;
    wire [11:0] ring_ay = ring_dy_d1 < 0 ? -ring_dy_d1 : ring_dy_d1;

    wire [1:0] ring_quadrant = ring_dy_d1 < 0 ? (ring_dx_d1 < 0 ? 2'd3 : 2'd0) :
                                                        (ring_dx_d1 < 0 ? 2'd2 : 2'd1);
    // Only pixels inside the 45 pixel bounding box can pass the radius test.
    wire [6:0] ring_sum_small = ring_ax[5:0] + ring_ay[5:0];
    wire [5:0] ring_fraction = ring_quadrant[0] ? ring_ay[5:0] : ring_ax[5:0];
    wire [8:0] ring_progress = (ring_quadrant[1] ? {1'b0,ring_sum_small,1'b0} : 9'd0)
                             + (ring_quadrant[0] ? {2'b0,ring_sum_small} : 9'd0)
                             + {3'b0,ring_fraction};
    reg [5:0] ring_ax_d2, ring_ay_d2;
    reg [6:0] ring_sum_d2;
    reg [8:0] ring_progress_d2;
    reg [11:0] ring_x_sq_d3, ring_y_sq_d3;
    reg [18:0] ring_position_d3, ring_health_d3;
    wire [12:0] ring_radius_sq = {1'b0,ring_x_sq_d3} + {1'b0,ring_y_sq_d3};
    always @(posedge w_clk_25M) begin
        ring_dx_d1 <= $signed({1'b0,w_cur_x}) - $signed({1'b0,w_boss_center_x});
        ring_dy_d1 <= $signed({1'b0,w_cur_y}) - $signed({1'b0,w_boss_center_y});
        ring_hp_d1 <= r_boss_hp;
        ring_max_hp_d1 <= phase_hp(r_boss_phase);
        ring_visible_d1 <= game_state == ST_PLAY && r_boss_hp != 0 && w_in_play;

        ring_ax_d2 <= ring_ax[5:0];
        ring_ay_d2 <= ring_ay[5:0];
        ring_sum_d2 <= ring_sum_small;
        ring_progress_d2 <= ring_progress;
        ring_hp_d2 <= ring_hp_d1;
        ring_max_hp_d2 <= ring_max_hp_d1;
        ring_visible_d2 <= ring_visible_d1 && ring_ax <= 45 && ring_ay <= 45;

        ring_x_sq_d3 <= ring_ax_d2 * ring_ax_d2;
        ring_y_sq_d3 <= ring_ay_d2 * ring_ay_d2;
        ring_position_d3 <= ring_progress_d2 * ring_max_hp_d2;
        ring_health_d3 <= (ring_hp_d2 * ring_sum_d2) << 2;
        ring_visible_d3 <= ring_visible_d2;

        r_is_boss_hp_d4 <= ring_visible_d3 && ring_radius_sq >= 13'd1764 &&
                           ring_radius_sq <= 13'd2025 && ring_position_d3 <= ring_health_d3;
    end
    assign w_boss_hp_color = r_boss_phase[0] ? 12'hfff : 12'hf44;
    wire w_is_boss_bd = (w_cur_x >= r_boss_x && w_cur_x < r_boss_x + BOSS_W &&
                         w_cur_y >= r_boss_y && w_cur_y < r_boss_y + BOSS_H) && (r_boss_hp > 0);
    wire w_player_visible = (r_inv_cnt == 0) ? 1'b1 : r_inv_cnt[3];

    // ==========================================
    // 11. 四阶（_d4）完全深度延迟对齐机制
    // ==========================================
    // Marker is centered on the same (+14,+23) point used by collision.
    wire signed [11:0] focus_dx = $signed({1'b0,w_cur_x}) - $signed({1'b0,r_player_x}) - 12'sd14;
    wire signed [11:0] focus_dy = $signed({1'b0,w_cur_y}) - $signed({1'b0,r_player_y}) - 12'sd23;
    wire focus_center = focus_dx >= -1 && focus_dx <= 1 && focus_dy >= -1 && focus_dy <= 1;
    wire focus_ring = focus_dx >= -3 && focus_dx <= 3 && focus_dy >= -3 && focus_dy <= 3 &&
                      (focus_dx == -3 || focus_dx == 3 || focus_dy == -3 || focus_dy == 3);
    reg [3:0] r_focus_center, r_focus_ring;
    reg r_p_area_d1, r_p_area_d2, r_p_area_d3, r_p_area_d4;
    reg r_v_en_d1, r_v_en_d2, r_v_en_d3, r_v_en_d4;
    reg r_in_play_d1, r_in_play_d2, r_in_play_d3, r_in_play_d4;
    reg r_border_d1, r_border_d2, r_border_d3, r_border_d4;
    reg r_in_ui_d1, r_in_ui_d2, r_in_ui_d3, r_in_ui_d4;
    reg r_ui_border_d1, r_ui_border_d2, r_ui_border_d3, r_ui_border_d4;
    reg r_font_on_d3, r_font_on_d4;
    reg r_is_boss_bd_d1, r_is_boss_bd_d2, r_is_boss_bd_d3, r_is_boss_bd_d4;
    reg r_pbul_draw_d1, r_pbul_draw_d2, r_pbul_draw_d3, r_pbul_draw_d4;
    reg r_ebul_draw_d1, r_ebul_draw_d2, r_ebul_draw_d3;
    reg r_card2_draw_d2, r_card2_draw_d3;
    reg r_card7_draw_d1, r_card7_draw_d2, r_card7_draw_d3;
    reg r_card1_draw_d1, r_card1_draw_d2, r_card1_draw_d3;
    reg [11:0] r_card1_color_d1, r_card1_color_d2, r_card1_color_d3;
    reg [1:0] r_card1_opacity_d1,r_card1_opacity_d2,r_card1_opacity_d3;
    reg [11:0] r_card7_color_d1, r_card7_color_d2, r_card7_color_d3;
    reg [11:0] r_card2_color_d2, r_card2_color_d3;
    reg r_ebul_frozen_d1, r_ebul_frozen_d2, r_ebul_frozen_d3; // 冻结态标记, 与 ebul_draw 同步延迟
    reg r_player_visible_d1, r_player_visible_d2, r_player_visible_d3, r_player_visible_d4;
    reg [11:0] r_boss_hp_color_d1, r_boss_hp_color_d2, r_boss_hp_color_d3, r_boss_hp_color_d4;
    reg [11:0] r_font_color_d3, r_font_color_d4;

    // 背景控制流水对齐通道
    reg [11:0] r_bg_pixel_d1;
    reg r_bg_black_d1, r_bg_black_d2, r_bg_black_d3, r_bg_black_d4;

    always @(posedge w_clk_25M) begin
        r_focus_center <= {r_focus_center[2:0], i_sw_slow && game_state == ST_PLAY && focus_center};
        r_focus_ring <= {r_focus_ring[2:0], i_sw_slow && game_state == ST_PLAY && focus_ring};
        // 延迟一级 (_d1)
        r_p_area_d1      <= (w_cur_x >= r_player_x && w_cur_x < r_player_x + 28 && w_cur_y >= r_player_y && w_cur_y < r_player_y + 46);
        r_v_en_d1        <= w_video_en;
        r_in_play_d1     <= w_in_play;
        r_border_d1      <= w_play_border;
        r_in_ui_d1       <= w_in_ui;
        r_ui_border_d1   <= w_ui_border;
        r_is_boss_bd_d1  <= w_is_boss_bd;
        r_pbul_draw_d1   <= w_pbul_draw;
        r_ebul_draw_d1   <= (w_ebul_draw && r_boss_phase != 3'd1) | r_laser_draw_d0;
        r_card7_draw_d1 <= w_card7_draw;
        r_card1_draw_d1 <= w_card1_draw;
        r_card1_color_d1 <= w_card1_color;
        r_card1_opacity_d1 <= w_card1_opacity;
        r_card7_color_d1 <= w_card7_color;
        r_ebul_frozen_d1 <= w_ebul_frozen;
        r_player_visible_d1 <= w_player_visible;
        r_boss_hp_color_d1  <= w_boss_hp_color;

        r_bg_pixel_index_d1 <= w_bg_pixel_index; // 暂存 1 拍背景显存索引值，用于流水线对齐控制
        r_bg_black_d1       <= r_bg_black;

        // 延迟二级 (_d2)
        r_p_area_d2      <= r_p_area_d1;
        r_v_en_d2        <= r_v_en_d1;
        r_in_play_d2     <= r_in_play_d1;
        r_border_d2      <= r_border_d1;
        r_in_ui_d2       <= r_in_ui_d1;
        r_ui_border_d2   <= r_ui_border_d1;
        r_is_boss_bd_d2  <= r_is_boss_bd_d1;
        r_pbul_draw_d2   <= r_pbul_draw_d1;
        r_card2_draw_d2 <= w_card2_draw;
        r_card7_draw_d2 <= r_card7_draw_d1;
        r_card1_draw_d2 <= r_card1_draw_d1;
        r_card1_color_d2 <= r_card1_color_d1;
        r_card1_opacity_d2 <= r_card1_opacity_d1;
        r_card7_color_d2 <= r_card7_color_d1;
        r_card2_color_d2 <= w_card2_color;
        r_ebul_draw_d2   <= r_ebul_draw_d1; // 背景显存延迟对齐通路
        r_ebul_frozen_d2 <= r_ebul_frozen_d1;
        r_player_visible_d2 <= r_player_visible_d1;
        r_boss_hp_color_d2  <= r_boss_hp_color_d1;
        r_bg_black_d2       <= r_bg_black_d1;

        // 延迟三级 (_d3)
        r_p_area_d3      <= r_p_area_d2;
        r_v_en_d3        <= r_v_en_d2;
        r_in_play_d3     <= r_in_play_d2;
        r_border_d3      <= r_border_d2;
        r_in_ui_d3       <= r_in_ui_d2;
        r_ui_border_d3   <= r_ui_border_d2;
        r_font_on_d3     <= |font_hit;
        r_is_boss_bd_d3  <= r_is_boss_bd_d2;
        r_pbul_draw_d3   <= r_pbul_draw_d2;
        r_card2_draw_d3 <= r_card2_draw_d2;
        r_card7_draw_d3 <= r_card7_draw_d2;
        r_card1_draw_d3 <= r_card1_draw_d2;
        r_card1_color_d3 <= r_card1_color_d2;
        r_card1_opacity_d3 <= r_card1_opacity_d2;
        r_card7_color_d3 <= r_card7_color_d2;
        r_card2_color_d3 <= r_card2_color_d2;
        r_ebul_draw_d3   <= r_ebul_draw_d2;
        r_ebul_frozen_d3 <= r_ebul_frozen_d2;
        r_player_visible_d3 <= r_player_visible_d2;
        r_boss_hp_color_d3  <= r_boss_hp_color_d2;
        r_font_color_d3     <= (font_hit[2] && message_tint_d2[2]) ? 12'hF00 :
                               (font_hit[2] && message_tint_d2[1]) ? 12'h0F0 :
                               (font_hit[2] && message_tint_d2[0]) ? 12'h0FF :
                               (font_hit[4] && boss_zero_d2) ? 12'hF00 : 12'hFFF;
        r_bg_black_d3       <= r_bg_black_d2;

        // 延迟四级 (_d4)
        r_p_area_d4      <= r_p_area_d3;
        r_v_en_d4        <= r_v_en_d3;
        r_in_play_d4     <= r_in_play_d3;
        r_border_d4      <= r_border_d3;
        r_in_ui_d4       <= r_in_ui_d3;
        r_ui_border_d4   <= r_ui_border_d3;
        r_font_on_d4     <= r_font_on_d3;
        r_is_boss_bd_d4  <= r_is_boss_bd_d3;
        r_pbul_draw_d4   <= r_pbul_draw_d3;
        r_player_visible_d4 <= r_player_visible_d3;
        r_boss_hp_color_d4  <= r_boss_hp_color_d3;
        r_font_color_d4     <= r_font_color_d3;
        r_bg_black_d4       <= r_bg_black_d3;
    end

    // 结合裁剪使能信号进行多路混合，未裁剪区域输出调色板译码后的 12 位 RGB 真彩色
    wire [11:0] w_bg_final_pixel = (r_bg_black_d4) ? 12'h000 : w_bg_pixel_rgb;

    // Four-step alpha approximates the birth animation over the background.
    function [3:0] card1_blend_channel;
        input [3:0] foreground,background;
        input [1:0] opacity;
        reg [6:0] mixed;
        begin
            case (opacity)
                0: mixed = background*3 + foreground;
                1: mixed = background*2 + foreground*2;
                2: mixed = background + foreground*3;
                default: mixed = foreground*4;
            endcase
            card1_blend_channel=mixed>>2;
        end
    endfunction
    wire [11:0] w_card1_blended={
        card1_blend_channel(r_card1_color_d3[11:8],w_bg_final_pixel[11:8],r_card1_opacity_d3),
        card1_blend_channel(r_card1_color_d3[7:4],w_bg_final_pixel[7:4],r_card1_opacity_d3),
        card1_blend_channel(r_card1_color_d3[3:0],w_bg_final_pixel[3:0],r_card1_opacity_d3)};

    // 优先级混色输出
    assign vga_data_pin =
        (!r_v_en_d4) ? 12'h000 :
        (r_border_d4) ? 12'hFFF :
        (r_font_on_d4) ? r_font_color_d4 :
        (r_in_ui_d4) ? w_ui_pixel_rgb :
        (!r_in_play_d4) ? 12'h000 :
        (r_is_boss_hp_d4) ? r_boss_hp_color_d4 : // 渲染管线末端混合，血条应用独立阶段色
        (r_focus_center[3]) ? 12'hfff :
        (r_focus_ring[3]) ? 12'hf44 :
        (r_p_area_d4 && w_player_pixel != 12'hf0f && r_player_visible_d4) ? w_player_pixel :
        (r_pbul_draw_d4) ? 12'h0FF :
        (r_is_boss_bd_d4 && w_boss_pixel != 12'hf0f) ? w_boss_pixel : // Boss 本体应用原始 ROM 纹理色
        (r_card1_draw_d3) ? w_card1_blended :
        (r_card2_draw_d3) ? r_card2_color_d3 :
        (r_card7_draw_d3) ? r_card7_color_d3 :
        (r_ebul_draw_d3) ? (r_boss_phase == 3'd1 ? (r_ebul_frozen_d3 ? 12'hbbf : 12'h33f) : r_boss_phase == 3'd4 ? (r_ebul_frozen_d3 ? 12'hFFF : 12'hF22) : (r_ebul_frozen_d3 ? 12'hFFF : 12'hFF0)) : // 冻结态白色, 其余黄色
        w_bg_final_pixel;

    // ==========================================

endmodule
