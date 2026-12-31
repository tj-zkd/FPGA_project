`timescale 1ns / 1ps

// One curve-laser trajectory, renderer and collision detector. The caller
// owns emission timing and can clear the unit when the phase changes.
module curve_laser_unit (
    input trig_wr,input [12:0] trig_addr,input [31:0] trig_value,
    input wire clk, reset_n, clear, start, frame_pulse,
    input wire signed [19:0] start_x, start_y,
    input wire signed [15:0] start_angle,
    input wire signed [17:0] start_speed,
    input wire [9:0] start_width,
    input wire [15:0] start_0, duration_0, start_1, duration_1,
    input wire signed [17:0] acceleration_0, acceleration_1,
    input wire signed [15:0] turn_rate_0, turn_rate_1,
    input wire [9:0] scan_x, scan_y, player_x, player_y,
    input wire player_invincible,
    output wire draw, hit, busy
);
    reg [9:0] width;
    reg [2:0] render_frame_delay;
    wire [5:0] read_offset;
    wire read_valid, motion_active, motion_busy, render_busy;
    wire signed [19:0] read_x, read_y;
    wire signed [15:0] lookup_angle;
    wire signed [15:0] lookup_cos, lookup_sin;
    wire [6:0] point_count;

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            width <= 0;
            render_frame_delay <= 0;
        end else if (clear || start) begin
            render_frame_delay <= 0;
            if (start) width <= start_width;
        end else begin
            render_frame_delay <= {render_frame_delay[1:0], frame_pulse};
        end
    end

    angle_lut u_lookup(.trig_wr(trig_wr),.trig_addr(trig_addr),.trig_value(trig_value),
        .aclk(clk), .s_axis_phase_tvalid(1'b1),
        .s_axis_phase_tdata(lookup_angle), .m_axis_dout_tdata({lookup_sin, lookup_cos})
    );
    curve_laser_motion u_motion (
        .clk(clk), .reset_n(reset_n), .clear(clear), .start(start), .frame_pulse(frame_pulse),
        .start_x(start_x), .start_y(start_y), .start_angle(start_angle), .start_speed(start_speed),
        .start_0(start_0), .duration_0(duration_0), .start_1(start_1), .duration_1(duration_1),
        .acceleration_0(acceleration_0), .acceleration_1(acceleration_1),
        .turn_rate_0(turn_rate_0), .turn_rate_1(turn_rate_1),
        .lookup_angle(lookup_angle), .lookup_cos(lookup_cos), .lookup_sin(lookup_sin),
        .read_offset(read_offset), .read_valid(read_valid), .read_x(read_x), .read_y(read_y),
        .active(motion_active), .busy(motion_busy), .point_count(point_count)
    );
    curve_laser_render u_render (
        .clk(clk), .reset_n(reset_n), .clear(clear | start), .frame_pulse(render_frame_delay[2]),
        .active(motion_active), .point_count(point_count), .width(width),
        .read_offset(read_offset), .read_valid(read_valid), .read_x(read_x), .read_y(read_y),
        .scan_x(scan_x), .scan_y(scan_y), .player_x(player_x), .player_y(player_y),
        .player_invincible(player_invincible), .draw(draw), .hit(hit), .busy(render_busy)
    );
    assign busy = motion_busy | render_busy;
endmodule
