`timescale 1ns/1ps
// Adapted from local FPGA-Touhou technical document, section 5.2.
module touhou_core #(
    // Zero leaves the laser unassigned; 1..6 selects its firing phase.
    parameter DDR_VIDEO=0,parameter [2:0] LASER_PHASE = 3'd0
)(
 input rv_ready,input [7:0] rv_count,output [10:0] rv_snapshot,output rv_consume,
 input [15:0] copy_addr,input [19:0] hp_pixel,output [7:0] laser_copy,output [11:0] bullet_copy,output video_capture,
 input wire textures_ready,output wire [5:0] sound_events,output wire paused,
 output wire rot_start,
 output wire [15:0] rot_angle,
 input wire rot_done,
 input wire [31:0] rot_result,
 output wire [17:0] mac_x_A,
 output wire [17:0] mac_x_B,
 output wire [47:0] mac_x_C,
 input wire [47:0] mac_x_P,
 output wire [17:0] mac_y_A,
 output wire [17:0] mac_y_B,
 output wire [47:0] mac_y_C,
 input wire [47:0] mac_y_P,
 output wire [31:0] araddr,
 output wire arvalid,
 input wire arready,
 input wire [63:0] rdata,
 input wire rvalid,
 input wire rlast,
 input wire [1:0] rresp,
 output wire rready,
 input wire pixel_clk, reset_n,
 input wire [9:0] scan_x, scan_y,
 input wire scan_en, scan_vs,
 input wire i_btn_up,i_btn_down,i_btn_left,i_btn_right,i_btn_start,i_btn_slow,
 output wire [11:0] vga_data_pin
);
 wire w_clk_25M=pixel_clk;
 wire trig_ready,trig_wr,final_req;
 wire [15:0] final_angle;
 wire [12:0] trig_addr;
 wire [31:0] trig_value,steer_value;
 wire [11:0] steer1,steer2,steer3;
 // Phase 1 movement, phase 2 launches and phase 4 movement are exclusive.
 junko_trig_service trig_service(.clk(pixel_clk),.reset_n(reset_n),
  .final_req(final_req),.final_angle(final_angle),.rot_start(rot_start),.rot_angle(rot_angle),
  .rot_done(rot_done),.rot_result(rot_result),.ready(trig_ready),.wr(trig_wr),
  .addr(trig_addr),.value(trig_value),.steer_index(steer1|steer2|steer3),.steer_value(steer_value));
 wire w_rst_n=reset_n && trig_ready;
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
    reg [3:0] r_lives;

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
    wire miss_clear = w_frame_pulse && game_state==ST_PLAY && r_hit_flag && !w_player_invincible;
    always @(posedge w_clk_25M) begin
        if (!w_rst_n) r_hit_flag <= 0;
        else if (w_start_edge && game_state != ST_PLAY) r_hit_flag <= 0;
        else if (miss_clear || w_player_invincible) r_hit_flag<=0;
        else if (w_hit_pulse) r_hit_flag <= 1;
        else if (w_frame_pulse) r_hit_flag <= 0;
    end

    reg [9:0] r_boss_hp;
    reg [2:0] r_boss_phase;
    // Independent settings for nonspell 1, spell 1, nonspell 2, spell 2,
    // nonspell 3 and spell 3. Times are in seconds at 60 frames per second.
    localparam [9:0] PHASE_HP_1 = 100, PHASE_HP_2 = 100, PHASE_HP_3 = 100,
                     PHASE_HP_4 = 100, PHASE_HP_5 = 100, PHASE_HP_6 = 200;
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
    wire spell_move_mode=r_boss_phase==3'd4;
    wire move_enable=game_state==ST_PLAY && r_boss_hp!=0 &&
        (r_boss_phase==1 || (spell_move_mode && r_card1_entry_age>=60));
    assign steer3=12'd0;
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
    boss1_motion #(.DUAL(1)) u_boss1_motion(.steer_index(steer1),.steer_value(steer_value),.clk(w_clk_25M),.reset_n(w_rst_n),
        .enable(move_enable),.spell_mode(spell_move_mode),.spell_launch(w_card2_steer_start),.spell_seed(r_phase1_rng),
        .frame_pulse(w_frame_pulse),.initial_x(spell_move_mode ? r_boss_x : BOSS_X_INIT),.initial_y(spell_move_mode ? r_boss_y : BOSS_Y_INIT),
        .player_x(r_player_x+10'd14),.x(w_boss1_x),.y(w_boss1_y),
        .moving(w_boss1_moving),.direction_right(w_boss1_right),.rng_state(w_boss1_rng));
    assign w_card2_boss_x=w_boss1_x;
    assign w_card2_boss_y=w_boss1_y;
    assign w_card2_boss_moving=w_boss1_moving;
    assign w_card2_boss_right=w_boss1_right;
    wire [9:0] w_boss_center_x = r_boss_x + 10'd28;
    wire [9:0] w_boss_center_y = r_boss_y + 10'd37;

    localparam P_BULLET_NUM = 8;
    localparam P_SHOOT_PERIOD = 8;
    localparam P_BULLET_SPEED = 8;

    reg [9:0] p_bul_x[0:P_BULLET_NUM-1];
    reg [9:0] p_bul_y[0:P_BULLET_NUM-1];
    reg [P_BULLET_NUM-1:0] p_bul_act;
    wire [P_BULLET_NUM-1:0] w_boss_hit_slots;
    reg [6:0] fairy_l,fairy_r;
    wire intro=r_boss_phase==0;
    wire [7:0] hit_l,hit_r;
    function [3:0] hits8(input [7:0] bits);
      integer h;begin hits8=0;for(h=0;h<8;h=h+1)hits8=hits8+bits[h];end
    endfunction
    wire [3:0] dmg_l=hits8(hit_l),dmg_r=hits8(hit_r);
    wire [6:0] next_l=fairy_l>dmg_l ? fairy_l-dmg_l : 0;
    wire [6:0] next_r=fairy_r>dmg_r ? fairy_r-dmg_r : 0;
    genvar hit_slot;
    generate for (hit_slot = 0; hit_slot < P_BULLET_NUM; hit_slot = hit_slot + 1) begin : g_boss_hit
        wire in_row=intro && p_bul_act[hit_slot] && p_bul_y[hit_slot]>84 && p_bul_y[hit_slot]<132;
        assign hit_l[hit_slot]=in_row && fairy_l!=0 && p_bul_x[hit_slot]>104 && p_bul_x[hit_slot]<148;
        assign hit_r[hit_slot]=in_row && fairy_r!=0 && p_bul_x[hit_slot]>296 && p_bul_x[hit_slot]<340;
        assign w_boss_hit_slots[hit_slot] = intro ? hit_l[hit_slot] | hit_r[hit_slot] : p_bul_act[hit_slot] &&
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
            r_boss_hp <= 0; r_phase_seconds <= PHASE_TIME_1; r_phase_frame <= 0; p_bul_act <= 0; p_ptr <= 0; r_p_fire_cd <= 0;
            r_boss_x <= BOSS_X_INIT; r_boss_y <= BOSS_Y_INIT;
            r_boss_dir_right <= 1'b1; r_boss_dir_down <= 1'b1;
            r_boss_move_active <= 1'b0; r_boss_move_timer <= BOSS_WAIT_FRAMES;
            fairy_l<=40;fairy_r<=40;r_boss_phase <= 0; r_angle_step <= 16'sd1500;
            r_motion_phase <= 0; r_card2_move_wait <= 0; r_card2_move_pending <= 0; r_card1_entry_age <= 0; r_card1_start_x <= BOSS_X_INIT; r_card1_start_y <= BOSS_Y_INIT;
            game_state <= ST_START; r_lives <= 4'd8;
        end else if (w_start_edge && game_state != ST_PLAY) begin
            r_player_x <= 208; r_player_y <= 400; r_player_fx <= 0; r_player_fy <= 0; r_inv_cnt <= 0;
            r_boss_hp <= 0; r_phase_seconds <= PHASE_TIME_1; r_phase_frame <= 0; p_bul_act <= 0; p_ptr <= 0; r_p_fire_cd <= 0;
            r_boss_x <= BOSS_X_INIT; r_boss_y <= BOSS_Y_INIT;
            r_boss_dir_right <= 1'b1; r_boss_dir_down <= 1'b1;
            r_boss_move_active <= 1'b0; r_boss_move_timer <= BOSS_WAIT_FRAMES;
            fairy_l<=40;fairy_r<=40;r_boss_phase <= 0; r_angle_step <= 16'sd1500;
            r_motion_phase <= 0; r_card2_move_wait <= 0; r_card2_move_pending <= 0; r_card1_entry_age <= 0; r_card1_start_x <= BOSS_X_INIT; r_card1_start_y <= BOSS_Y_INIT;
            game_state <= ST_PLAY; r_lives <= 4'd8;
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
                        else if (hit_l[j] || hit_r[j]) p_bul_act[j]<=0;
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
                if(intro)begin
                    fairy_l<=next_l;fairy_r<=next_r;
                    if(next_l==0 && next_r==0)begin
                     r_boss_phase<=1;r_boss_hp<=PHASE_HP_1;r_phase_seconds<=PHASE_TIME_1;
                     r_phase_frame<=0;p_bul_act<=0;r_boss_x<=BOSS_X_INIT;r_boss_y<=BOSS_Y_INIT;
                    end
                end else if (r_boss_hp == 0 || (r_boss_hp == 1 && |w_boss_hit_slots) ||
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
    reg [11:0] w_player_pixel;

    always @(*) begin
        if (i_btn_left) begin
            r_p_x_sheet = (w_frame_idx * 28) + dx;
        end else if (i_btn_right) begin
            r_p_x_sheet = (w_frame_idx * 28) + (27 - dx);
        end else begin
            r_p_x_sheet = (w_frame_idx * 28) + dx;
        end
    end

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
    reg [11:0] w_boss_pixel;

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

    // The playfield uses a solid black background.
    // TH15 panel: 92x224 indexed image, sampled at 2x scale.
    wire [9:0] ui_rel_x = (w_cur_x >= 436) ? w_cur_x - 436 : 0;
    wire [9:0] ui_rel_y = (w_cur_y >= 16) ? w_cur_y - 16 : 0;
    wire [3:0] ui_raw;
    wire [11:0] boss_raw, player_raw;
    reg [11:0] boss_d3, player_d3;
    reg [3:0] w_ui_pixel_index;
    junko_lines lines(.clk(pixel_clk),.reset_n(reset_n),.ready(textures_ready),
        .scan_en(scan_en),.x(scan_x),.y(scan_y),.boss_y(r_boss_y),.player_y(r_player_y),
        .moving(i_btn_left||i_btn_right),.bx(r_boss_x_sheet),.px(r_p_x_sheet),.ux(ui_rel_x[7:1]),
        .boss_pixel(boss_raw),.player_pixel(player_raw),.ui_pixel(ui_raw),
        .araddr(araddr),
 .arvalid(arvalid),
 .arready(arready),
 .rdata(rdata),
 .rvalid(rvalid),
 .rlast(rlast),
 .rresp(rresp),
 .rready(rready));
    always @(posedge pixel_clk) begin
        boss_d3<=boss_raw; player_d3<=player_raw;
        w_boss_pixel<=boss_d3; w_player_pixel<=player_d3;
        w_ui_pixel_index<=ui_raw;
    end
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

    angle_lut u_math(.trig_wr(trig_wr),.trig_addr(trig_addr),.trig_value(trig_value),.aclk(w_clk_25M), .s_axis_phase_tvalid(1'b1), .s_axis_phase_tdata(r_fire_angle), .m_axis_dout_tdata({w_sin, w_cos}));

    // 弹幕节奏已移入 gpu_bullet_manager：这里保持游戏中持续使能，
    // 模块内部按 60Hz pattern_timer 发射。
    // Every implemented boss phase has its own GPU pattern.  Restricting this
    // to phases 3..5 silently disabled the existing phase-1 and phase-2 cases.
    wire w_fire_en = (game_state==ST_PLAY && intro) || (game_state == ST_PLAY) && (r_boss_hp != 0) &&
                     (r_boss_phase >= 3'd1) && (r_boss_phase <= 3'd6) && (r_boss_phase != 3'd2) && (r_boss_phase != 3'd6);
    wire w_ebul_draw, w_ebul_frozen;
    wire signed [16:0] w_card2_aim_x, w_card2_aim_y;
    wire [5:0] w_card2_scatter_valid;
    wire [119:0] w_card2_scatter_x, w_card2_scatter_y;
    wire [11:0] w_card2_scatter_side;
    wire w_card2_draw, w_card2_hit, w_card2_render_busy;
    wire [11:0] w_card2_color;
    wire u_gpu_ebul_shot,u_card1_shot,u_card7_shot;
    boss_card2_engine #(.DDR_VIDEO(DDR_VIDEO)) u_card2(.hp_pixel(hp_pixel),.copy_addr(copy_addr),.laser_copy(laser_copy),.trig_wr(trig_wr),.trig_addr(trig_addr),.trig_value(trig_value),.miss_clear(miss_clear),
        .clk(w_clk_25M), .reset_n(w_rst_n),
        .enable(game_state == ST_PLAY && r_boss_hp != 0 && r_boss_phase == 3'd4),
        .frame_pulse(w_frame_pulse), .boss_x(w_boss_center_x), .boss_y(w_boss_center_y),
        .player_x(r_player_x), .player_y(r_player_y), .player_fx(r_player_fx),.player_fy(r_player_fy), .scan_x(w_cur_x), .scan_y(w_cur_y),
        .player_invincible(w_player_invincible), .aim_x(w_card2_aim_x), .aim_y(w_card2_aim_y),
        .draw(w_card2_draw), .hit(w_card2_hit), .graze(), .draw_color(w_card2_color), .scatter_valid(w_card2_scatter_valid),
        .scatter_x(w_card2_scatter_x), .scatter_y(w_card2_scatter_y), .scatter_side(w_card2_scatter_side),
        .render_busy(w_card2_render_busy),.move_start_aimed(w_card2_emit_aimed),.move_start_cross(w_card2_emit_cross)
    );

    // First spell uses its own paired bullet and moving-laser engine.
    // Phases 1/3/5 and the phase-4 scatter use the same atomic frame swap.
    wire w_shared_nonspell = w_fire_en;
    wire [2:0] w_gpu_stamp_shade;
    wire w_gpu_render_idle, w_shared_start, w_gpu_stamp_valid, w_gpu_stamp_highlight;
    wire [8:0] w_gpu_stamp_x, w_gpu_stamp_y;
    wire w_card1_draw,w_card1_hit,w_card1_busy,w_card1_overflow,w_card1_missed;
    wire [11:0] w_card1_color;
    wire [1:0] w_card1_opacity;
    wire final_bank;
 wire [3:0] final_we;
 wire [67:0] final_addr;
 wire [11:0] final_data;
 wire [2:0] final_pixel;
    // A single combinational circle test. At phase boundaries inactive
    // consumers are masked; no new latency is inserted into hit feedback.
    wire [19:0] c1x,c1y,c7x,c7y,cgx,cgy;
    wire [1:0] c7kind;
    wire owner1=r_boss_phase==2, owner7=r_boss_phase==6;
    wire shared_hit,shared_graze;
    player_bullet_collision common_circle(
      .bullet_x(owner1 ? c1x : owner7 ? c7x : cgx),
      .bullet_y(owner1 ? c1y : owner7 ? c7y : cgy),
      .player_x(r_player_x),.player_y(r_player_y),.player_fx(r_player_fx),.player_fy(r_player_fy),
      .radius_kind(owner7 ? c7kind : 2'd0),.hit(shared_hit),.graze(shared_graze));
    boss_card1_engine #(.EXTERNAL_CIRCLE(1),.DDR_VIDEO(DDR_VIDEO)) u_card1(.check_x(c1x),.check_y(c1y),.check_kind(),.shared_hit(owner1 && shared_hit),.shared_graze(owner1 && shared_graze),.hp_pixel(hp_pixel),.copy_addr(copy_addr),.bullet_copy(bullet_copy),.shot_written(u_card1_shot),.steer_index(steer2),.steer_value(steer_value),.final_mode(r_boss_phase==6),.miss_clear(miss_clear),
 .final_bank(final_bank),
 .final_we(final_we),
 .final_addr(final_addr),
 .final_data(final_data),
 .final_pixel(final_pixel),
 .clk(w_clk_25M),.reset_n(w_rst_n),
        .enable(game_state == ST_PLAY && r_boss_hp != 0 && r_boss_phase == 3'd2),
        .external_mode(w_shared_nonspell), .external_idle(w_gpu_render_idle),
        .external_phase(r_boss_phase),.external_shade(w_gpu_stamp_shade),
        .external_pixel_valid(w_gpu_stamp_valid), .external_highlight(w_gpu_stamp_highlight),
        .external_x(w_gpu_stamp_x), .external_y(w_gpu_stamp_y), .external_start(w_shared_start),
        .frame_pulse(w_frame_pulse),.boss_x(w_boss_center_x),.boss_y(w_boss_center_y),
        .player_x(r_player_x),.player_y(r_player_y),.player_fx(r_player_fx),.player_fy(r_player_fy),.scan_x(w_cur_x),.scan_y(w_cur_y),
        .player_invincible(w_player_invincible),.rng_seed(r_phase1_rng),.draw(w_card1_draw),.color(w_card1_color),.opacity(w_card1_opacity),
        .hit(w_card1_hit),.graze(),.busy(w_card1_busy),.overflow(w_card1_overflow),.missed_frame(w_card1_missed));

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
        end else if (miss_clear || !w_laser_enabled) begin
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
    boss_card7_engine #(.EXTERNAL_CIRCLE(1)) u_card7(.check_x(c7x),.check_y(c7y),.check_kind(c7kind),.shared_hit(owner7 && shared_hit),.shared_graze(owner7 && shared_graze),.shot_written(u_card7_shot),.miss_clear(miss_clear),
 .rot_start(final_req),
 .rot_angle(final_angle),
 .rot_done(rot_done && trig_ready),
 .rot_result(rot_result),
 .mac_x_A(mac_x_A),
 .mac_x_B(mac_x_B),
 .mac_x_C(mac_x_C),
 .mac_x_P(mac_x_P),
 .mac_y_A(mac_y_A),
 .mac_y_B(mac_y_B),
 .mac_y_C(mac_y_C),
 .mac_y_P(mac_y_P),
 .final_bank(final_bank),
 .final_we(final_we),
 .final_addr(final_addr),
 .final_data(final_data),
 .final_pixel(final_pixel),
 .clk(w_clk_25M),.reset_n(w_rst_n),
        .enable(game_state == ST_PLAY && r_boss_hp != 0 && r_boss_phase == 3'd6),
        .frame_pulse(w_frame_pulse),.boss_x(w_boss_center_x),.boss_y(w_boss_center_y),
        .boss_hp(r_boss_hp),.player_x(r_player_x),.player_y(r_player_y),.player_fx(r_player_fx),.player_fy(r_player_fy),
        .scan_x(w_cur_x),.scan_y(w_cur_y),.player_invincible(w_player_invincible),
        .draw(w_card7_draw),.color(w_card7_color),.hit(w_card7_hit),.graze(),
        .busy(w_card7_busy),.overflow(w_card7_overflow),.missed_frame(w_card7_missed));
    assign w_hit_pulse = w_bullet_hit_pulse | w_laser_hit | w_card1_hit | w_card2_hit | w_card7_hit;
    // The bullet bitmap is synchronously read; match its one-cycle latency.
    reg r_laser_draw_d0;
    always @(posedge w_clk_25M) r_laser_draw_d0 <= w_laser_draw;

    gpu_bullet_manager #(.EXTERNAL_CIRCLE(1),.N_BULLETS(512)) u_gpu_ebul(.check_x(cgx),.check_y(cgy),.check_kind(),.shared_hit((!owner1 && !owner7) && shared_hit),.shared_graze((!owner1 && !owner7) && shared_graze),.rv_ready(rv_ready),.rv_count(rv_count),.rv_snapshot(rv_snapshot),.rv_consume(rv_consume),.fairy_alive({fairy_r!=0,fairy_l!=0}),.shot_written(u_gpu_ebul_shot),.trig_wr(trig_wr),.trig_addr(trig_addr),.trig_value(trig_value),
        .i_clk_25M(w_clk_25M),
        .i_rst_n(w_rst_n),
        .i_clear(miss_clear || (w_start_edge && game_state != ST_PLAY)),
        .i_frame_pulse(w_shared_nonspell ? w_shared_start : w_frame_pulse), .i_cur_x(w_cur_x), .i_cur_y(w_cur_y),
        .i_player_x(r_player_x), .i_player_y(r_player_y), .i_player_fx(r_player_fx), .i_player_fy(r_player_fy), .i_player_inv(w_player_invincible),
        .i_fire_en(w_fire_en), .i_pattern_phase(r_boss_phase), .i_boss_x(w_boss_center_x), .i_boss_y(w_boss_center_y),
        .i_vx_raw(w_cos), .i_vy_raw(w_sin),
        .i_card2_scatter_valid(w_card2_scatter_valid), .i_card2_scatter_x(w_card2_scatter_x),
        .i_card2_scatter_y(w_card2_scatter_y), .i_card2_scatter_side(w_card2_scatter_side),
        .o_aim_x(w_card2_aim_x), .o_aim_y(w_card2_aim_y),
        .o_render_idle(w_gpu_render_idle), .o_stamp_valid(w_gpu_stamp_valid),.o_stamp_shade(w_gpu_stamp_shade),
        .o_stamp_x(w_gpu_stamp_x), .o_stamp_y(w_gpu_stamp_y), .o_stamp_highlight(w_gpu_stamp_highlight),
        .o_bullet_draw(w_ebul_draw), .o_bullet_frozen(w_ebul_frozen), .o_hit_event(w_bullet_hit_pulse), .o_graze_event()
    );

    // ==========================================
    // 8. 全幅 8位对8位 BCD 加减分数系统
    // ==========================================
    reg [31:0] r_score_bcd;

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

    always @(posedge w_clk_25M) begin
        if (!w_rst_n || (w_start_edge && game_state != ST_PLAY)) begin
            r_score_bcd <= 0;
        end else if (game_state == ST_PLAY && w_frame_pulse) begin
            if (r_hit_flag && !w_player_invincible)
                r_score_bcd <= bcd_sub_1000(r_score_bcd);
            else
                r_score_bcd <= bcd_add_8_full(r_score_bcd, 32'h00000001);
        end
    end

    // ==========================================
    // 9. UI 文字与色块渲染 (物理字模区域)
    // ==========================================
    // High-contrast 5x7 glyphs in a 7x9 cell, doubled on screen.
    reg [62:0] font_rom [0:31];
    initial begin
        font_rom[0] = 63'h00388932a6488e00;
        font_rom[1] = 63'h0010604081020e00;
        font_rom[2] = 63'h0038881041041f00;
        font_rom[3] = 63'h00780811c0409e00;
        font_rom[4] = 63'h000830a247c10200;
        font_rom[5] = 63'h007c8103c0409e00;
        font_rom[6] = 63'h00388103c4488e00;
        font_rom[7] = 63'h007c082082040800;
        font_rom[8] = 63'h00388911c4488e00;
        font_rom[9] = 63'h00388911e0408e00;
        font_rom[10] = 63'h00388913e4489100;
        font_rom[11] = 63'h007c8103c4081f00;
        font_rom[12] = 63'h003c8102e4488f00;
        font_rom[13] = 63'h0044d952a4489100;
        font_rom[14] = 63'h0038891224488e00;
        font_rom[15] = 63'h00788913c5091100;
        font_rom[16] = 63'h0044891224450400;
        font_rom[17] = 63'h004488a081020400;
        font_rom[18] = 63'h0044891224488e00;
        font_rom[19] = 63'h00448912a54d9100;
        font_rom[20] = 63'h0038204081020e00;
        font_rom[21] = 63'h0044c95264489100;
        font_rom[22] = 63'h0040810204081f00;
        font_rom[23] = 63'h007c8103c4081000;
        font_rom[24] = 63'h0000000000000000;
        font_rom[25] = 63'h0000204001020000;
        font_rom[26] = 63'h007c082082081f00;
        font_rom[27] = 63'h00788913c4489e00;
        font_rom[28] = 63'h003c8101c0409e00;
        font_rom[29] = 63'h00788913c4081000;
        font_rom[30] = 63'h007c204081020400;
        font_rom[31] = 63'h003c810204080f00;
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

    wire w_in_score_label = (w_cur_x >= 464 && w_cur_x < 544 && w_cur_y >= 32 && w_cur_y < 50);
    reg [4:0] cur_score_label;
    always @(*) begin
        case ((w_cur_x - 464) >> 4)
            0: cur_score_label=28; 1: cur_score_label=31; 2: cur_score_label=14;
            3: cur_score_label=15; 4: cur_score_label=11;
            default: cur_score_label=24;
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
            6: cur_life_val = {1'b0, r_lives};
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
    reg [4:0] font_glyph_d1 [0:6];
    reg [2:0] font_x_d1 [0:6];
    reg [3:0] font_y_d1 [0:6];
    reg [6:0] font_window_d1, font_window_d2;
    reg [5:0] font_index_d2 [0:6];
    reg [62:0] font_bits_d2 [0:6];
    reg [2:0] message_tint_d1, message_tint_d2;
    reg boss_zero_d1, boss_zero_d2;
    wire [6:0] font_hit;
    genvar font_layer;
    generate for (font_layer=0; font_layer<7; font_layer=font_layer+1) begin : font_pipeline
        always @(posedge w_clk_25M) begin
            font_bits_d2[font_layer] <= font_rom[font_glyph_d1[font_layer]];
            font_index_d2[font_layer] <= (4'd8-font_y_d1[font_layer])*6'd7 +
                                         (3'd6-font_x_d1[font_layer]);
        end
        assign font_hit[font_layer] = font_window_d2[font_layer] &&
                                       font_bits_d2[font_layer][font_index_d2[font_layer]];
    end endgenerate

    always @(posedge w_clk_25M) begin
        font_glyph_d1[6] <= cur_score_label;
        font_x_d1[6] <= ((w_cur_x-464) & 15) >> 1;
        font_y_d1[6] <= (w_cur_y-32) >> 1;
        font_glyph_d1[0] <= cur_ui_val;
        font_x_d1[0] <= ui_pixel_x;
        font_y_d1[0] <= ui_pixel_y;
        font_glyph_d1[1] <= cur_life_val;
        font_x_d1[1] <= life_pixel_x;
        font_y_d1[1] <= life_pixel_y;
        font_glyph_d1[2] <= cur_msg_val;
        font_x_d1[2] <= msg_pixel_x;
        font_y_d1[2] <= msg_pixel_y;
        font_glyph_d1[3] <= 0;
        font_x_d1[3] <= 0;
        font_y_d1[3] <= 0;
        font_glyph_d1[4] <= cur_boss_val;
        font_x_d1[4] <= boss_pixel_x;
        font_y_d1[4] <= boss_pixel_y;
        font_glyph_d1[5] <= {1'b0,timer_digit};
        font_x_d1[5] <= timer_x[3:1];
        font_y_d1[5] <= timer_y[4:1];
        font_window_d1[6] <= w_in_score_label && (((w_cur_x-464) & 15) >> 1) < 7;
        font_window_d1[0] <= w_in_score_area && ui_pixel_x < 7 && ui_pixel_y < 9;
        font_window_d1[1] <= w_in_life_area && life_pixel_x < 7 && life_pixel_y < 9;
        font_window_d1[2] <= w_in_msg_area && (game_state != ST_PLAY || r_pause) && msg_pixel_x < 7 && msg_pixel_y < 9;
        font_window_d1[3] <= 0;
        font_window_d1[4] <= !intro && w_in_boss_area && boss_pixel_x < 7 && boss_pixel_y < 9;
        font_window_d1[5] <= !intro && game_state == ST_PLAY && w_cur_x >= 376 && w_cur_x < 408 &&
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
        r_ebul_draw_d1   <= r_laser_draw_d0;
        r_card7_draw_d1 <= w_card7_draw;
        r_card1_draw_d1 <= w_card1_draw;
        r_card1_color_d1 <= w_card1_color;
        r_card1_opacity_d1 <= w_card1_opacity;
        r_card7_color_d1 <= w_card7_color;
        r_ebul_frozen_d1 <= w_ebul_frozen;
        r_player_visible_d1 <= w_player_visible;
        r_boss_hp_color_d1  <= w_boss_hp_color;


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
    end

    // 结合裁剪使能信号进行多路混合，未裁剪区域输出调色板译码后的 12 位 RGB 真彩色
    wire [11:0] w_bg_final_pixel = 12'h000;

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
    wire [12:0] fairy_pixel;
    fairy_pair pair_display(pixel_clk,game_state==ST_PLAY && intro,w_cur_x,w_cur_y,
                            r_anim_timer[4:3],fairy_l,fairy_r,fairy_pixel);
    wire shard_draw;
    wire [11:0] shard_color;
    junko_shatter shards(.clk(pixel_clk),.rstn(w_rst_n),.tick(w_frame_pulse),
      .miss(miss_clear),.restart(w_start_edge && game_state!=ST_PLAY),
      .de(scan_en),.x(w_cur_x),.y(w_cur_y),
      .enemy(r_card1_draw_d3 || r_card2_draw_d3 || r_card7_draw_d3 || r_ebul_draw_d3),
      .tint(r_card1_draw_d3 ? w_card1_blended : r_card2_draw_d3 ? r_card2_color_d3 :
            r_card7_draw_d3 ? r_card7_color_d3 : 12'hcff),
      .draw(shard_draw),.color(shard_color));
    assign vga_data_pin =
        (!r_v_en_d4) ? 12'h000 :
        (r_border_d4) ? 12'hFFF :
        (r_font_on_d4) ? r_font_color_d4 :
        (r_in_ui_d4) ? w_ui_pixel_rgb :
        (!r_in_play_d4) ? 12'h000 :
        (r_is_boss_hp_d4) ? r_boss_hp_color_d4 : // 渲染管线末端混合，血条应用独立阶段色
        (r_focus_center[3]) ? 12'hfff :
        (r_focus_ring[3]) ? 12'hf44 :
        // Enemy fire stays visible over opaque character and shot pixels.
        (r_card1_draw_d3) ? w_card1_blended :
        (r_card2_draw_d3) ? r_card2_color_d3 :
        (r_card7_draw_d3) ? r_card7_color_d3 :
        (r_p_area_d4 && w_player_pixel != 12'hf0f && r_player_visible_d4) ? w_player_pixel :
        (r_pbul_draw_d4) ? 12'h0FF :
        shard_draw && !r_ebul_draw_d3 ? shard_color :
        fairy_pixel[12] ? fairy_pixel[11:0] :
        (r_is_boss_bd_d4 && w_boss_pixel != 12'hf0f) ? w_boss_pixel : // Boss 本体应用原始 ROM 纹理色
        (r_ebul_draw_d3) ? (r_boss_phase == 3'd1 ? (r_ebul_frozen_d3 ? 12'hbbf : 12'h33f) : r_boss_phase == 3'd4 ? (r_ebul_frozen_d3 ? 12'hFFF : 12'hF22) : (r_boss_phase == 3'd3 || r_boss_phase == 3'd5) ? (r_ebul_frozen_d3 ? 12'hFFF : 12'h36F) : (r_ebul_frozen_d3 ? 12'hFFF : 12'hFF0)) : // 冻结态白色, 其余黄色
        w_bg_final_pixel;

    // ==========================================

assign paused=r_pause;
 wire play_tick=w_frame_pulse && game_state==ST_PLAY;
 reg [2:0] last_audio_phase;
 reg [1:0] last_audio_state;
 always @(posedge pixel_clk)begin
  last_audio_phase<=w_rst_n ? r_boss_phase : 3'd1;
  last_audio_state<=w_rst_n ? game_state : ST_START;
 end
 wire boss_down=last_audio_state==ST_PLAY && game_state==ST_VICTORY;
 wire cast_spell=game_state==ST_PLAY && last_audio_phase!=r_boss_phase &&
                 (r_boss_phase==2 || r_boss_phase==4 || r_boss_phase==6);
 // Coalesce a volley into one trigger. Limit rapid streams to 20 Hz.
 reg [1:0] shot_hold;
 wire boss_shot=game_state==ST_PLAY && !r_pause && !miss_clear && !shot_hold &&
  (u_gpu_ebul_shot || u_card1_shot || u_card7_shot ||
   (r_boss_phase==4 && (w_card2_emit_aimed || w_card2_emit_cross)));
 always @(posedge pixel_clk)begin
  if(!w_rst_n || game_state!=ST_PLAY || last_audio_phase!=r_boss_phase)shot_hold<=0;
  else if(boss_shot)shot_hold<=3;
  else if(w_frame_pulse && shot_hold!=0)shot_hold<=shot_hold-1'b1;
 end
 assign video_capture=w_frame_pulse && game_state==ST_PLAY && !miss_clear &&
    (r_boss_phase==6 ? !w_card7_busy : !w_card1_busy) &&
    (r_boss_phase!=4 || !w_card2_render_busy);
 assign sound_events={boss_shot,boss_down,cast_spell, miss_clear,
 play_tick && (|w_boss_hit_slots),play_tick && i_sw_shoot && r_p_fire_cd==0 && w_p_fire_slot_valid};
endmodule

// Visual-only snapshot. One sampled enemy pixel per 4x4 quadrant.
// Capture uses the compositor coordinates; inverse mapping spans four stages.
module junko_shatter(input clk,rstn,tick,miss,restart,de,input [9:0] x,y,
 input enemy,input [11:0] tint,output draw,output [11:0] color);
 reg [4:0] left;
 reg captured;
 reg [9:0] cx[0:3],cy[0:3];
 reg [3:0] vis;
 integer i;
 always @(posedge clk)begin
  cx[0]<=x;cy[0]<=y;vis<={vis[2:0],de};
  for(i=1;i<4;i=i+1)begin cx[i]<=cx[i-1];cy[i]<=cy[i-1];end
  if(!rstn || restart)begin left<=0;captured<=0;end
  else if(miss)begin left<=captured ? 18 : 0;captured<=0;end
  else if(left!=0)begin if(tick)left<=left-1'b1;end
  else if(vis[3] && cx[3]==415 && cy[3]==463)captured<=1;
 end
 wire [4:0] age=18-left;
 wire [9:0] wx=cx[3]-32,wy=cy[3]-16;
 wire write_en=vis[3] && left==0 && wx<384 && wy<448;
 wire [11:0] wa=wy[8:3]*48+wx[8:3];
 wire [1:0] hue=!enemy ? 0 : tint[11:8]>tint[3:0] ? 2 : tint[7:4]>=13 ? 3 : 1;
 wire [11:0] layers[0:3];
 genvar g;
 generate for(g=0;g<4;g=g+1)begin: shard
  localparam integer OX=(g%2)*4+2, OY=(g/2)*4+2;
  localparam integer FAST=(g==0 || g==3);
  // A ballistic arc plus a row-dependent sideways kick.
  wire [9:0] fall=(age*age)>>4;
  wire [9:0] vy=FAST ? age : age+(age>>1);
  reg [9:0] u1,v1;
  wire [9:0] vx=age+(v1[3] ? age : age>>1);
  wire [9:0] u=u1+((g%2) ? -vx : vx);
  wire [3:0] hash=u[6:3]^v1[7:4]^g;
  reg [11:0] ra;
  reg inside2,inside3;
  reg [2:0] dx,dy;
  reg [3:0] seed;
  (* ram_style="block" *) reg [1:0] mask[0:2687];
  reg [1:0] sample_q;
  reg [11:0] rgb;
  wire [3:0] ax=dx>3 ? dx-4'd3 : 4'd3-dx;
  wire [3:0] ay=dy>3 ? dy-4'd3 : 4'd3-dy;
  wire slant=seed[0]^age[1];
  wire facet=age<3 ? ax+ay<=3 :
             age<10 ? (slant ? ax+2*ay<=2 : ay+2*ax<=2) :
             ax+ay<=(age<14 ? 1 : 0);
  wire [11:0] base=sample_q==2 ? 12'hf86 : sample_q==3 ? 12'h9ff : 12'h6af;
  always @(posedge clk)begin
   if(write_en && wx[2:0]==OX && wy[2:0]==OY)mask[wa]<=hue;
   u1<=x-32-OX+3;
   v1<=y-16-OY+3-fall+((g/2) ? -vy : vy);
   ra<=v1[8:3]*48+u[8:3];
   inside2<=u<384 && v1<448 && age<11+hash[2:0];
   dx<=u[2:0];dy<=v1[2:0];seed<=hash;
   sample_q<=mask[ra];
   inside3<=inside2 && facet;
   rgb<=(!inside3 || sample_q==0 || !left) ? 0 :
        age<2 ? 12'hfff : age<9 ? base :
        age<14 ? ((base>>1)&12'h777) : ((base>>2)&12'h333);
  end
  assign layers[g]=rgb;
 end endgenerate
 assign color=layers[0]|layers[1]|layers[2]|layers[3];
 assign draw=left!=0 && |color;
endmodule

module fairy_pair(input clk,active,input [9:0] x,y,input [1:0] anim,
 input [6:0] left_hp,right_hp,output reg [12:0] pixel);
 (* rom_style="block" *) reg [12:0] sprite[0:16383];
 initial $readmemh("game_assets/fairy.mem",sprite);
 wire right=x>=224;
 wire [9:0] u=x-(right ? 288 : 96),v=y-80;
 wire [6:0] hp=right ? right_hp : left_hp;
 wire [9:0] bar_x=x-(right ? 300 : 108);
 reg [13:0] addr;
 reg [12:0] tex,tex3;
 reg [2:0] valid,bar,filled;
 always @(posedge clk)begin
  addr<={anim^{1'b0,right},v[5:0],right ? ~u[5:0] : u[5:0]};
  tex<=sprite[addr];tex3<=tex;
  valid<={valid[1:0],active && hp!=0 && u<64 && v<64};
  bar<={bar[1:0],active && hp!=0 && y>=74 && y<77 && bar_x<40};
  filled<={filled[1:0],bar_x<hp};
  pixel<=bar[2] ? (filled[2] ? 13'h1fbd : 13'h1436) : valid[2] ? tex3 : 0;
 end
endmodule
