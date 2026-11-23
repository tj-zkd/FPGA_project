`timescale 1ns / 1ps

// Easy second spell. Six boundary projectiles each own one impact emitter.
// The 24 curve histories share a half-resolution playfield bitmap.
module boss_card2_engine (
    input wire clk, reset_n, enable, frame_pulse,
    input wire [9:0] boss_x, boss_y, player_x, player_y, scan_x, scan_y,
    input wire player_invincible,
    input wire signed [16:0] aim_x, aim_y,
    output wire draw, hit,
    output wire [11:0] draw_color,
    output wire [5:0] scatter_valid,
    output wire [119:0] scatter_x, scatter_y,
    output wire [11:0] scatter_side,
    output wire render_busy
);
    wire emit_aimed, emit_cross;
    boss_card2_scheduler u_schedule(.clk(clk),.reset_n(reset_n),.enable(enable),
        .frame_pulse(frame_pulse),.emit_aimed(emit_aimed),.emit_cross(emit_cross));
    wire [5:0] seed_active, seed_trigger;
    wire signed [19:0] seed_x [0:5], seed_y [0:5];
    wire [1:0] seed_side [0:5];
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
        boss_card2_boundary u_seed(.clk(clk),.reset_n(reset_n),.clear(!enable),
            .frame_pulse(frame_pulse),.start(start_seed),.start_x(origin_x),.start_y(origin_y),
            .velocity_x(seed_vx),.velocity_y(seed_vy),.active(seed_active[e]),
            .triggered(seed_trigger[e]),.x(seed_x[e]),.y(seed_y[e]),.side(seed_side[e]));
        assign scatter_valid[e] = enable && emitter_active[e] && emitter_age[e] < 60;
        assign scatter_x[e*20 +: 20] = emitter_x[e];
        assign scatter_y[e*20 +: 20] = emitter_y[e];
        assign scatter_side[e*2 +: 2] = emitter_side[e];
        always @(posedge clk or negedge reset_n) begin
            if(!reset_n) begin
                emitter_active[e] <= 0; emitter_age[e] <= 0;
                emitter_x[e] <= 0; emitter_y[e] <= 0; emitter_side[e] <= 0;
            end else if(!enable) begin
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
            curve_laser_motion u_curve(.clk(clk),.reset_n(reset_n),.clear(!enable || !emitter_active[e]),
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
        else if(!enable) frame_delay <= 0;
        else frame_delay <= {frame_delay[1:0],frame_pulse};
    end
    wire curve_draw, curve_hit;
    curve_laser_shared_render u_render(.clk(clk),.reset_n(reset_n),.clear(!enable),
        .frame_pulse(frame_delay[2]),.laser_index(laser_index),.read_offset(read_offset),
        .selected_active(laser_index < 24 ? curve_active[laser_index] : 1'b0),
        .selected_count(laser_index < 24 ? curve_count[laser_index] : 7'd0),
        .read_valid(laser_index < 24 ? curve_valid[laser_index] : 1'b0),
        .read_x(laser_index < 24 ? curve_x[laser_index] : 20'sd0),
        .read_y(laser_index < 24 ? curve_y[laser_index] : 20'sd0),
        .scan_x(scan_x),.scan_y(scan_y),.player_x(player_x),.player_y(player_y),
        .player_invincible(player_invincible),.draw(curve_draw),.hit(curve_hit),.busy(render_busy));

    // Draw seeds and cardinal fixed beams combinationally, then match the
    // synchronous bitmap's one-clock read latency.
    integer i;
    reg direct_draw, direct_hit, seed_cover;
    reg [11:0] seed_address;
    reg signed [15:0] seed_u, seed_v;
    reg seed_cover_d0;
    wire [11:0] seed_pixel;
    card2_seed_rom u_seed_rom(.clka(clk), .addra(seed_address), .douta(seed_pixel));
    reg signed [15:0] dx,dy,pdx,pdy;
    reg [9:0] beam_half, beam_draw_half, beam_length;
    reg visible_beam;
    always @(*) begin
        direct_draw=0; direct_hit=0; seed_cover=0; seed_address=0; seed_u=0; seed_v=0; dx=0;dy=0;pdx=0;pdy=0;beam_half=0;beam_draw_half=0;beam_length=0;visible_beam=0;
        for(i=0;i<6;i=i+1) begin
            dx=$signed({1'b0,scan_x})-($signed(seed_x[i])>>>6);
            dy=$signed({1'b0,scan_y})-($signed(seed_y[i])>>>6);
            pdx=$signed({1'b0,player_x})+16'sd14-($signed(seed_x[i])>>>6);
            pdy=$signed({1'b0,player_y})+16'sd23-($signed(seed_y[i])>>>6);
            if(seed_active[i]) begin
                if(dx>=-32 && dx<32 && dy>=-32 && dy<32) begin
                    seed_u=dx+32; seed_v=dy+32;
                    seed_address={seed_v[5:0],seed_u[5:0]}; seed_cover=1;
                end
                if(pdx>=-12 && pdx<=12 && pdy>=-12 && pdy<=12) direct_hit=1;
            end
            dx=$signed({1'b0,scan_x})-($signed(emitter_x[i])>>>6);
            dy=$signed({1'b0,scan_y})-($signed(emitter_y[i])>>>6);
            pdx=$signed({1'b0,player_x})+16'sd14-($signed(emitter_x[i])>>>6);
            pdy=$signed({1'b0,player_y})+16'sd23-($signed(emitter_y[i])>>>6);
            visible_beam=emitter_active[i] && emitter_age[i]>=20 && emitter_age[i]<140;
            if(emitter_age[i]<50) beam_half=((emitter_age[i]-20)*24)/30;
            else if(emitter_age[i]<110) beam_half=24;
            else beam_half=((140-emitter_age[i])*24)/30;
            // Approximate the bright centre of the textured beam separately from its hit area.
            beam_draw_half=(beam_half*7+23)/24;
            // The stationary beam grows throughout its delay and warmup.
            if(emitter_age[i]<32) beam_length=emitter_age[i]*16;
            else beam_length=512;
            if(visible_beam && beam_half!=0) begin
                case(emitter_side[i])
                0: begin if(dx>=0 && dx<beam_length && dy>=-$signed({1'b0,beam_draw_half}) && dy<$signed({1'b0,beam_draw_half})) direct_draw=1;
                         if(pdx>=0 && pdx<beam_length && pdy>=-$signed({1'b0,beam_half}) && pdy<$signed({1'b0,beam_half})) direct_hit=1; end
                1: begin if(dx<=0 && -dx<beam_length && dy>=-$signed({1'b0,beam_draw_half}) && dy<$signed({1'b0,beam_draw_half})) direct_draw=1;
                         if(pdx<=0 && -pdx<beam_length && pdy>=-$signed({1'b0,beam_half}) && pdy<$signed({1'b0,beam_half})) direct_hit=1; end
                2: begin if(dy>=0 && dy<beam_length && dx>=-$signed({1'b0,beam_draw_half}) && dx<$signed({1'b0,beam_draw_half})) direct_draw=1;
                         if(pdy>=0 && pdy<beam_length && pdx>=-$signed({1'b0,beam_half}) && pdx<$signed({1'b0,beam_half})) direct_hit=1; end
                3: begin if(dy<=0 && -dy<beam_length && dx>=-$signed({1'b0,beam_draw_half}) && dx<$signed({1'b0,beam_draw_half})) direct_draw=1;
                         if(pdy<=0 && -pdy<beam_length && pdx>=-$signed({1'b0,beam_half}) && pdx<$signed({1'b0,beam_half})) direct_hit=1; end
                endcase
            end
        end
    end
    reg direct_draw_d0;
    always @(posedge clk) begin
        direct_draw_d0 <= enable && direct_draw;
        seed_cover_d0 <= enable && seed_cover;
    end
    wire seed_visible = seed_cover_d0 && seed_pixel != 12'hf0f;
    assign draw = enable && (curve_draw || direct_draw_d0 || seed_visible);
    assign draw_color = seed_visible ? seed_pixel : 12'hd9f;
    assign hit = enable && (curve_hit || (frame_pulse && direct_hit && !player_invincible));
endmodule
