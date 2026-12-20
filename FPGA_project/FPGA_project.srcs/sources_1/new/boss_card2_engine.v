`timescale 1ns / 1ps

// Easy second spell. Six boundary projectiles each own one impact emitter.
// The 24 curve histories share a half-resolution playfield bitmap.
module boss_card2_engine (
    input wire clk, reset_n, enable, frame_pulse, miss_clear,
    input wire [9:0] boss_x, boss_y, player_x, player_y, scan_x, scan_y,
 input wire [6:0] player_fx,player_fy,
    input wire player_invincible,
    input wire signed [16:0] aim_x, aim_y,
    output wire draw, hit,
    output reg graze,
    output wire [11:0] draw_color,
    output wire [5:0] scatter_valid,
    output wire [119:0] scatter_x, scatter_y,
    output wire [11:0] scatter_side,
    output wire render_busy,
    output wire move_start_aimed, move_start_cross
);
    wire emit_aimed, emit_cross;
    assign move_start_aimed = emit_aimed;
    assign move_start_cross = emit_cross;
    boss_card2_scheduler u_schedule(.clk(clk),.reset_n(reset_n),.enable(enable),
        .frame_pulse(frame_pulse),.emit_aimed(emit_aimed),.emit_cross(emit_cross));
    wire [5:0] seed_active, seed_trigger, seed_hit, seed_graze;
    wire signed [19:0] seed_x [0:5], seed_y [0:5];
    wire [1:0] seed_side [0:5];
    wire [7:0] seed_age [0:5];
    reg [5:0] emitter_active;
    reg [7:0] emitter_age [0:5];
    reg signed [19:0] emitter_x [0:5], emitter_y [0:5];
    reg [1:0] emitter_side [0:5];
    wire signed [19:0] origin_x = $signed({1'b0,boss_x,6'b0});
    wire signed [19:0] origin_y = $signed({1'b0,boss_y,6'b0});
    // A coincident player and boss use the interpreter's downward fallback.
    wire aim_zero = aim_x == 0 && aim_y == 0;
    wire signed [19:0] aimed_vx = aim_zero ? 20'sd0 : $signed(aim_x) >>> 6;
    wire signed [19:0] aimed_vy = aim_zero ? 20'sd256 : $signed(aim_y) >>> 6;
    genvar e, c;
    generate for(e=0;e<6;e=e+1) begin : g_emitters
        wire start_seed = e==0 ? (emit_aimed && !seed_active[0] && !emitter_active[0]) :
                          e==1 ? (emit_aimed && (seed_active[0] || emitter_active[0]) &&
                                  !seed_active[1] && !emitter_active[1]) :
                                 (emit_cross && e<4 && !seed_active[e] && !emitter_active[e]);
        wire signed [19:0] seed_vx = e<2 ? aimed_vx : (e==2 || e==4) ? -20'sd147 : 20'sd147;
        wire signed [19:0] seed_vy = e<2 ? aimed_vy : e<4 ? -20'sd355 : 20'sd355;
        boss_card2_boundary u_seed(.clk(clk),.reset_n(reset_n),.clear(!enable || miss_clear),
            .frame_pulse(frame_pulse),.start(start_seed),.start_x(origin_x),.start_y(origin_y),
            .velocity_x(seed_vx),.velocity_y(seed_vy),.active(seed_active[e]),
            .triggered(seed_trigger[e]),.age(seed_age[e]),.x(seed_x[e]),.y(seed_y[e]),.side(seed_side[e]));
        player_bullet_collision u_seed_collision(.bullet_x(seed_x[e]),.bullet_y(seed_y[e]),
            .player_x(player_x),.player_y(player_y),.player_fx(player_fx),.player_fy(player_fy),.radius_kind(2'd2),
            .hit(seed_hit[e]),.graze(seed_graze[e]));
        assign scatter_valid[e] = enable && emitter_active[e] && emitter_age[e] < 60;
        assign scatter_x[e*20 +: 20] = emitter_x[e];
        assign scatter_y[e*20 +: 20] = emitter_y[e];
        assign scatter_side[e*2 +: 2] = emitter_side[e];
        always @(posedge clk or negedge reset_n) begin
            if(!reset_n) begin
                emitter_active[e] <= 0; emitter_age[e] <= 0;
                emitter_x[e] <= 0; emitter_y[e] <= 0; emitter_side[e] <= 0;
            end else if(!enable || miss_clear) begin
                emitter_active[e] <= 0; emitter_age[e] <= 0;
            end else if(seed_trigger[e]) begin
                emitter_active[e] <= 1; emitter_age[e] <= 0;
                emitter_x[e] <= seed_x[e]; emitter_y[e] <= seed_y[e]; emitter_side[e] <= seed_side[e];
            end else if(frame_pulse && emitter_active[e]) begin
                if(emitter_age[e] == 199) begin emitter_active[e] <= 0; emitter_age[e] <= 0; end
                else emitter_age[e] <= emitter_age[e] + 1'b1;
            end
        end
    end endgenerate

    wire [4:0] laser_index;
    wire [5:0] read_offset;
    wire [23:0] curve_active, curve_valid;
    wire [6:0] curve_count [0:23];
    wire signed [19:0] curve_x [0:23], curve_y [0:23];
    generate for(e=0;e<6;e=e+1) begin : g_curve_emitter
        for(c=0;c<4;c=c+1) begin : g_curve
            localparam integer ID=e*4+c;
            localparam signed [18:0] OFFSET = c==0 ? 19'sd4289 : c==1 ? -19'sd4289 : c==2 ? 19'sd6434 : -19'sd6434;
            localparam signed [15:0] TURN = (c==0 || c==2) ? -16'sd286 : 16'sd286;
            wire signed [18:0] base = emitter_side[e]==0 ? 19'sd0 : emitter_side[e]==1 ? 19'sd25736 :
                                      emitter_side[e]==2 ? 19'sd12868 : -19'sd12868;
            wire signed [18:0] raw_angle = base + OFFSET;
            wire signed [18:0] wrapped_angle = raw_angle > 19'sd25736 ? raw_angle-19'sd51472 :
                                               raw_angle < -19'sd25736 ? raw_angle+19'sd51472 : raw_angle;
            wire start_curve = enable && frame_pulse && emitter_active[e] && emitter_age[e] == c*10;
            wire signed [15:0] lookup_angle, lookup_cos, lookup_sin;
            wire motion_busy;
            angle_lut u_lookup(.aclk(clk),.s_axis_phase_tvalid(enable && emitter_active[e]),.s_axis_phase_tdata(lookup_angle),
                .m_axis_dout_tdata({lookup_sin,lookup_cos}));
            curve_laser_motion #(.SYNC_HISTORY(1)) u_curve(.clk(clk),.reset_n(reset_n),.clear(!enable || miss_clear || !emitter_active[e]),
                .start(start_curve),.frame_pulse(frame_pulse),.start_x(emitter_x[e]),.start_y(emitter_y[e]),
                .start_angle(wrapped_angle[15:0]),.start_speed(18'sd98304),
                .start_0(16'd0),.duration_0(16'd30),.start_1(16'd30),.duration_1(16'd30),
                .acceleration_0(18'sd0),.acceleration_1(18'sd0),.turn_rate_0(TURN),.turn_rate_1(-TURN),
                .lookup_angle(lookup_angle),.lookup_cos(lookup_cos),.lookup_sin(lookup_sin),
                .read_offset(read_offset),.read_valid(curve_valid[ID]),.read_x(curve_x[ID]),.read_y(curve_y[ID]),
                .active(curve_active[ID]),.busy(motion_busy),.point_count(curve_count[ID]));
        end
    end endgenerate
    reg [2:0] frame_delay;
    always @(posedge clk or negedge reset_n) begin
        if(!reset_n) frame_delay <= 0;
        else if(!enable || miss_clear) frame_delay <= 0;
        else frame_delay <= {frame_delay[1:0],frame_pulse};
    end
    wire curve_draw, curve_core, curve_hit, curve_graze;
    curve_laser_shared_render u_render(.clk(clk),.reset_n(reset_n),.clear(!enable || miss_clear),
        .frame_pulse(frame_delay[2]),.laser_index(laser_index),.read_offset(read_offset),
        .selected_active(laser_index < 24 ? curve_active[laser_index] : 1'b0),
        .selected_count(laser_index < 24 ? curve_count[laser_index] : 7'd0),
        .read_valid(laser_index < 24 ? curve_valid[laser_index] : 1'b0),
        .read_x(laser_index < 24 ? curve_x[laser_index] : 20'sd0),
        .read_y(laser_index < 24 ? curve_y[laser_index] : 20'sd0),
        .scan_x(scan_x),.scan_y(scan_y),.player_x(player_x),.player_y(player_y),.player_fx(player_fx),.player_fy(player_fy),
        .player_invincible(player_invincible),.draw(curve_draw),.core(curve_core),.hit(curve_hit),.graze(curve_graze),.busy(render_busy));

    // Draw seeds and cardinal fixed beams combinationally, then match the
    // synchronous bitmap's one-clock read latency.
    integer i;
    // Width is a function of frame age. Precompute the integer division.
    function [4:0] beam_width;
        input [7:0] age;
        begin
            case (age)
                8'd20, 8'd21, 8'd139: beam_width = 5'd0;
                8'd22, 8'd138: beam_width = 5'd1;
                8'd23, 8'd137: beam_width = 5'd2;
                8'd24, 8'd136: beam_width = 5'd3;
                8'd25, 8'd26, 8'd134, 8'd135: beam_width = 5'd4;
                8'd27, 8'd133: beam_width = 5'd5;
                8'd28, 8'd132: beam_width = 5'd6;
                8'd29, 8'd131: beam_width = 5'd7;
                8'd30, 8'd31, 8'd129, 8'd130: beam_width = 5'd8;
                8'd32, 8'd128: beam_width = 5'd9;
                8'd33, 8'd127: beam_width = 5'd10;
                8'd34, 8'd126: beam_width = 5'd11;
                8'd35, 8'd36, 8'd124, 8'd125: beam_width = 5'd12;
                8'd37, 8'd123: beam_width = 5'd13;
                8'd38, 8'd122: beam_width = 5'd14;
                8'd39, 8'd121: beam_width = 5'd15;
                8'd40, 8'd41, 8'd119, 8'd120: beam_width = 5'd16;
                8'd42, 8'd118: beam_width = 5'd17;
                8'd43, 8'd117: beam_width = 5'd18;
                8'd44, 8'd116: beam_width = 5'd19;
                8'd45, 8'd46, 8'd114, 8'd115: beam_width = 5'd20;
                8'd47, 8'd113: beam_width = 5'd21;
                8'd48, 8'd112: beam_width = 5'd22;
                8'd49, 8'd111: beam_width = 5'd23;
                8'd50, 8'd51, 8'd52, 8'd53, 8'd54, 8'd55, 8'd56, 8'd57: beam_width = 5'd24;
                8'd58, 8'd59, 8'd60, 8'd61, 8'd62, 8'd63, 8'd64, 8'd65: beam_width = 5'd24;
                8'd66, 8'd67, 8'd68, 8'd69, 8'd70, 8'd71, 8'd72, 8'd73: beam_width = 5'd24;
                8'd74, 8'd75, 8'd76, 8'd77, 8'd78, 8'd79, 8'd80, 8'd81: beam_width = 5'd24;
                8'd82, 8'd83, 8'd84, 8'd85, 8'd86, 8'd87, 8'd88, 8'd89: beam_width = 5'd24;
                8'd90, 8'd91, 8'd92, 8'd93, 8'd94, 8'd95, 8'd96, 8'd97: beam_width = 5'd24;
                8'd98, 8'd99, 8'd100, 8'd101, 8'd102, 8'd103, 8'd104, 8'd105: beam_width = 5'd24;
                8'd106, 8'd107, 8'd108, 8'd109, 8'd110: beam_width = 5'd24;
                default: beam_width = 0;
            endcase
        end
    endfunction

    // Capture the per-pixel beam geometry first.  The old six-emitter loop
    // repeatedly multiplexed deltas, ages and widths before its draw register,
    // placing a long serial comparator chain on the video-coordinate path.
    reg signed [15:0] beam_dx_q [0:5], beam_dy_q [0:5];
    reg [3:0] beam_side_q [0:5];
    reg beam_active_q [0:5];
    reg [4:0] beam_half_q [0:5], beam_draw_half_q [0:5];
    reg [9:0] beam_length_q [0:5];
    integer beam_cap;
    always @(posedge clk) begin
        for (beam_cap=0; beam_cap<6; beam_cap=beam_cap+1) begin
            beam_dx_q[beam_cap] <= $signed({1'b0,scan_x}) - ($signed(emitter_x[beam_cap]) >>> 6);
            beam_dy_q[beam_cap] <= $signed({1'b0,scan_y}) - ($signed(emitter_y[beam_cap]) >>> 6);
            beam_side_q[beam_cap] <= emitter_side[beam_cap];
            beam_active_q[beam_cap] <= emitter_active[beam_cap] && emitter_age[beam_cap]>=20 && emitter_age[beam_cap]<140;
            beam_half_q[beam_cap] <= beam_width(emitter_age[beam_cap]);
            beam_draw_half_q[beam_cap] <= (beam_width(emitter_age[beam_cap])*7+23)/24;
            beam_length_q[beam_cap] <= emitter_age[beam_cap]<32 ? emitter_age[beam_cap]*16 : 10'd512;
        end
    end
    wire [5:0] beam_draw_hit, beam_core_hit;
    genvar beam_g;
    generate for (beam_g=0; beam_g<6; beam_g=beam_g+1) begin : beam_pixel_test
        wire horizontal = (beam_side_q[beam_g]==0 && beam_dx_q[beam_g]>=0 && beam_dx_q[beam_g]<beam_length_q[beam_g]) ||
                          (beam_side_q[beam_g]==1 && beam_dx_q[beam_g]<=0 && beam_dx_q[beam_g]>-$signed({6'd0,beam_length_q[beam_g]}));
        wire vertical = (beam_side_q[beam_g]==2 && beam_dy_q[beam_g]>=0 && beam_dy_q[beam_g]<beam_length_q[beam_g]) ||
                        (beam_side_q[beam_g]==3 && beam_dy_q[beam_g]<=0 && beam_dy_q[beam_g]>-$signed({6'd0,beam_length_q[beam_g]}));
        wire horizontal_cross = beam_side_q[beam_g]<2 && beam_dy_q[beam_g]>=-$signed({11'd0,beam_draw_half_q[beam_g]}) &&
                                beam_dy_q[beam_g]<$signed({11'd0,beam_draw_half_q[beam_g]});
        wire vertical_cross = beam_side_q[beam_g]>=2 && beam_dx_q[beam_g]>=-$signed({11'd0,beam_draw_half_q[beam_g]}) &&
                              beam_dx_q[beam_g]<$signed({11'd0,beam_draw_half_q[beam_g]});
        wire horizontal_core = beam_dy_q[beam_g] >= -$signed({12'd0,beam_draw_half_q[beam_g][4:1]}) &&
                               beam_dy_q[beam_g] < $signed({12'd0,beam_draw_half_q[beam_g][4:1]});
        wire vertical_core = beam_dx_q[beam_g] >= -$signed({12'd0,beam_draw_half_q[beam_g][4:1]}) &&
                             beam_dx_q[beam_g] < $signed({12'd0,beam_draw_half_q[beam_g][4:1]});
        assign beam_core_hit[beam_g] = beam_active_q[beam_g] && beam_half_q[beam_g]!=0 &&
                                       ((horizontal && horizontal_core) || (vertical && vertical_core));
        assign beam_draw_hit[beam_g] = beam_active_q[beam_g] && beam_half_q[beam_g]!=0 &&
                                         ((horizontal && horizontal_cross) || (vertical && vertical_cross));
    end endgenerate
    wire direct_draw = |beam_draw_hit;
    reg direct_hit, seed_cover;
    reg [11:0] seed_address;
    reg signed [15:0] seed_dx_q [0:5], seed_dy_q [0:5];
    reg [5:0] seed_active_q;
    integer seed_index, seed_select;
    always @(posedge clk) begin
        seed_active_q <= seed_active;
        for (seed_index=0; seed_index<6; seed_index=seed_index+1) begin
            seed_dx_q[seed_index] <= $signed({1'b0,scan_x})-($signed(seed_x[seed_index])>>>6);
            seed_dy_q[seed_index] <= $signed({1'b0,scan_y})-($signed(seed_y[seed_index])>>>6);
        end
    end
    always @* begin
        seed_cover=0;
        seed_address=0;
        for (seed_select=0; seed_select<6; seed_select=seed_select+1) begin
            if (seed_active_q[seed_select] && seed_dx_q[seed_select]>=-32 && seed_dx_q[seed_select]<32 &&
                seed_dy_q[seed_select]>=-32 && seed_dy_q[seed_select]<32) begin
                seed_cover=1;
                seed_address={seed_dy_q[seed_select][5:0]^6'd32,seed_dx_q[seed_select][5:0]^6'd32};
            end
        end
    end
    reg seed_cover_d0;
    wire [11:0] seed_pixel;
    card2_seed_rom u_seed_rom(.clka(clk), .addra(seed_address), .douta(seed_pixel));
    reg signed [21:0] pdx,pdy;
    reg [9:0] beam_half, beam_draw_half, beam_length, beam_hit_length;
    reg [9:0] collision_half_sixths, graze_half_sixths;
    reg beam_this_hit,beam_this_graze;
    reg visible_beam;
    reg [6:0] seed_graze_clock[0:5];
    reg [5:0] seed_graze_duration[0:5];
    reg [1:0] beam_graze_age[0:5];
    reg [5:0] beam_graze_active;
    integer gi;
    always @(posedge clk) begin
      graze<=curve_graze;
      for(gi=0;gi<6;gi=gi+1) begin
        if(!reset_n || !enable || miss_clear || !seed_active[gi]) begin seed_graze_clock[gi]<=0;seed_graze_duration[gi]<=0;end
        else if(frame_pulse && seed_age[gi]>=8 && seed_graze[gi]) begin
          if(seed_graze_clock[gi]==0 || seed_graze_clock[gi]>=60 || (seed_graze_duration[gi]>=45 && seed_graze_clock[gi]==30)) begin graze<=1;seed_graze_clock[gi]<=1;end
          else seed_graze_clock[gi]<=seed_graze_clock[gi]+1'b1;
          if(seed_graze_duration[gi]<45)seed_graze_duration[gi]<=seed_graze_duration[gi]+1'b1;
        end
        if(!reset_n || !enable || miss_clear || !emitter_active[gi]) beam_graze_age[gi]<=0;
        else if(frame_pulse && beam_graze_active[gi]) begin
          if(beam_graze_age[gi]==0)graze<=1;
          beam_graze_age[gi]<=beam_graze_age[gi]==2 ? 0 : beam_graze_age[gi]+1'b1;
        end
      end
    end
    always @(*) begin
        beam_graze_active=0;
        direct_hit=0; pdx=0;pdy=0;beam_half=0;beam_draw_half=0;beam_length=0;beam_hit_length=0;collision_half_sixths=0;graze_half_sixths=0;beam_this_hit=0;beam_this_graze=0;visible_beam=0;
        for(i=0;i<6;i=i+1) begin
            pdx=$signed({1'b0,player_x+10'd14,player_fx})-($signed(seed_x[i])<<<1);
            pdy=$signed({1'b0,player_y+10'd23,player_fy})-($signed(seed_y[i])<<<1);
            if(seed_active[i]) begin
                if(seed_age[i]>=8 && seed_hit[i]) direct_hit=1;
            end
            pdx=$signed({1'b0,player_x+10'd14,player_fx})-($signed(emitter_x[i])<<<1);
            pdy=$signed({1'b0,player_y+10'd23,player_fy})-($signed(emitter_y[i])<<<1);
            visible_beam=emitter_active[i] && emitter_age[i]>=20 && emitter_age[i]<110;
            beam_half=beam_width(emitter_age[i]);
            // Draw the fixed laser at the same visible width as the curves.
            // Keep its collision body narrower and include the player's
            // one-unit half-size in the center-distance test.
            beam_draw_half=(beam_half*7+23)/24;
            collision_half_sixths = 3*beam_draw_half;
            graze_half_sixths = 3*beam_draw_half+96;
            // The stationary beam grows throughout its delay and warmup.
            if(emitter_age[i]<32) beam_length=emitter_age[i]*16;
            else beam_length=512;
            beam_hit_length=(beam_length*9)/10;
            beam_this_hit=0;beam_this_graze=0;
            if(visible_beam && beam_half!=0) begin
                case(emitter_side[i])
                0: if(pdx>=-96 && pdx<=(($signed({1'b0,beam_hit_length})<<<7)+96) && (pdy*6)>=-(($signed({1'b0,collision_half_sixths})<<<7)+576) && (pdy*6)<=($signed({1'b0,collision_half_sixths})<<<7)+576) beam_this_hit=1;
                1: if(pdx<=96 && -pdx<=(($signed({1'b0,beam_hit_length})<<<7)+96) && (pdy*6)>=-(($signed({1'b0,collision_half_sixths})<<<7)+576) && (pdy*6)<=($signed({1'b0,collision_half_sixths})<<<7)+576) beam_this_hit=1;
                2: if(pdy>=-96 && pdy<=(($signed({1'b0,beam_hit_length})<<<7)+96) && (pdx*6)>=-(($signed({1'b0,collision_half_sixths})<<<7)+576) && (pdx*6)<=($signed({1'b0,collision_half_sixths})<<<7)+576) beam_this_hit=1;
                3: if(pdy<=96 && -pdy<=(($signed({1'b0,beam_hit_length})<<<7)+96) && (pdx*6)>=-(($signed({1'b0,collision_half_sixths})<<<7)+576) && (pdx*6)<=($signed({1'b0,collision_half_sixths})<<<7)+576) beam_this_hit=1;
                endcase
                case(emitter_side[i])
                0: if(pdx>=-2048 && pdx<=(($signed({1'b0,beam_hit_length})<<<7)+2048) && (pdy*6)>=-($signed({1'b0,graze_half_sixths})<<<7) && (pdy*6)<=($signed({1'b0,graze_half_sixths})<<<7)) beam_this_graze=1;
                1: if(pdx<=2048 && -pdx<=(($signed({1'b0,beam_hit_length})<<<7)+2048) && (pdy*6)>=-($signed({1'b0,graze_half_sixths})<<<7) && (pdy*6)<=($signed({1'b0,graze_half_sixths})<<<7)) beam_this_graze=1;
                2: if(pdy>=-2048 && pdy<=(($signed({1'b0,beam_hit_length})<<<7)+2048) && (pdx*6)>=-($signed({1'b0,graze_half_sixths})<<<7) && (pdx*6)<=($signed({1'b0,graze_half_sixths})<<<7)) beam_this_graze=1;
                3: if(pdy<=2048 && -pdy<=(($signed({1'b0,beam_hit_length})<<<7)+2048) && (pdx*6)>=-($signed({1'b0,graze_half_sixths})<<<7) && (pdx*6)<=($signed({1'b0,graze_half_sixths})<<<7)) beam_this_graze=1;
                endcase
                if(beam_this_hit)direct_hit=1;
                if(beam_this_graze && !beam_this_hit)beam_graze_active[i]=1;
            end
        end
    end
    reg direct_draw_d1, curve_draw_d1, direct_core_d1, curve_core_d1;
    always @(posedge clk) begin
        direct_draw_d1 <= enable && direct_draw;
        curve_draw_d1 <= curve_draw;
        direct_core_d1 <= enable && (|beam_core_hit);
        curve_core_d1 <= curve_core;
        seed_cover_d0 <= enable && seed_cover;
    end
    wire seed_visible = seed_cover_d0 && seed_pixel != 12'hf0f;
    assign draw = enable && (curve_draw_d1 || direct_draw_d1 || seed_visible);
    // Color 2 is a red texture with a pale center (laser1.png).
    assign draw_color = seed_visible ? seed_pixel :
                        (curve_core_d1 || direct_core_d1) ? 12'hfbb : 12'hf33;
    assign hit = enable && (curve_hit || (frame_pulse && direct_hit && !player_invincible));
endmodule
