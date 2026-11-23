`timescale 1ns / 1ps

// One atomic parameter set for a future curve-laser emitter.
// Positions and length use six fractional bits. Angles and speed use Q13.
// The two transform slots each specify their start frame, duration, linear
// acceleration and angular change per frame. Width is measured in pixels;
// sample_count is the number of curve samples.
module curve_laser_params (
    input wire clk,
    input wire reset_n,
    input wire clear,
    input wire load,
    input wire signed [19:0] in_x,
    input wire signed [19:0] in_y,
    input wire signed [15:0] in_angle,
    input wire signed [17:0] in_speed,
    input wire [15:0] in_length,
    input wire [9:0] in_width,
    input wire [15:0] in_sample_count,
    input wire [7:0] in_sprite,
    input wire [7:0] in_color,
    input wire [15:0] in_start_0,
    input wire [15:0] in_duration_0,
    input wire signed [17:0] in_acceleration_0,
    input wire signed [15:0] in_turn_rate_0,
    input wire [15:0] in_start_1,
    input wire [15:0] in_duration_1,
    input wire signed [17:0] in_acceleration_1,
    input wire signed [15:0] in_turn_rate_1,
    output reg valid,
    output reg signed [19:0] x,
    output reg signed [19:0] y,
    output reg signed [15:0] angle,
    output reg signed [17:0] speed,
    output reg [15:0] length,
    output reg [9:0] width,
    output reg [15:0] sample_count,
    output reg [7:0] sprite,
    output reg [7:0] color,
    output reg [15:0] start_0,
    output reg [15:0] duration_0,
    output reg signed [17:0] acceleration_0,
    output reg signed [15:0] turn_rate_0,
    output reg [15:0] start_1,
    output reg [15:0] duration_1,
    output reg signed [17:0] acceleration_1,
    output reg signed [15:0] turn_rate_1
);
    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            valid <= 1'b0;
            x <= 0; y <= 0; angle <= 0; speed <= 0;
            length <= 0; width <= 0; sample_count <= 0;
            sprite <= 0; color <= 0;
            start_0 <= 0; duration_0 <= 0; acceleration_0 <= 0; turn_rate_0 <= 0;
            start_1 <= 0; duration_1 <= 0; acceleration_1 <= 0; turn_rate_1 <= 0;
        end else if (clear) begin
            valid <= 1'b0;
        end else if (load) begin
            valid <= 1'b1;
            x <= in_x; y <= in_y; angle <= in_angle; speed <= in_speed;
            length <= in_length; width <= in_width; sample_count <= in_sample_count;
            sprite <= in_sprite; color <= in_color;
            start_0 <= in_start_0; duration_0 <= in_duration_0;
            acceleration_0 <= in_acceleration_0; turn_rate_0 <= in_turn_rate_0;
            start_1 <= in_start_1; duration_1 <= in_duration_1;
            acceleration_1 <= in_acceleration_1; turn_rate_1 <= in_turn_rate_1;
        end
    end
endmodule
