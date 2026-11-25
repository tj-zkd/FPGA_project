`timescale 1ns / 1ps

// One boundary-trigger projectile. Position and velocity have six fractional bits.
// A start is accepted only while idle. clear cancels the projectile.
module boss_card2_boundary (
    input wire clk,
    input wire reset_n,
    input wire clear,
    input wire frame_pulse,
    input wire start,
    input wire signed [19:0] start_x,
    input wire signed [19:0] start_y,
    input wire signed [19:0] velocity_x,
    input wire signed [19:0] velocity_y,
    output reg active,
    output reg [7:0] age,
    output reg triggered,
    output reg signed [19:0] x,
    output reg signed [19:0] y,
    // 0=left, 1=right, 2=top, 3=bottom.
    output reg [1:0] side
);
    localparam signed [20:0] LEFT = 21'sd2048;   // screen x=32
    localparam signed [20:0] RIGHT = 21'sd26624; // screen x=416
    localparam signed [20:0] TOP = 21'sd1024;    // screen y=16
    localparam signed [20:0] BOTTOM = 21'sd29696;// screen y=464
    reg signed [19:0] vx, vy;
    wire signed [20:0] next_x = $signed(x) + $signed(vx);
    wire signed [20:0] next_y = $signed(y) + $signed(vy);
    wire signed [20:0] clipped_x = next_x < LEFT ? LEFT : next_x > RIGHT ? RIGHT : next_x;
    wire signed [20:0] clipped_y = next_y < TOP ? TOP : next_y > BOTTOM ? BOTTOM : next_y;

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            active <= 1'b0;
            age <= 0;
            triggered <= 1'b0;
            x <= 0; y <= 0; vx <= 0; vy <= 0; side <= 0;
        end else begin
            triggered <= 1'b0;
            if (clear) begin
                active <= 1'b0;
            end else if (start && !active) begin
                active <= 1'b1;
                age <= 0;
                x <= start_x; y <= start_y;
                vx <= velocity_x; vy <= velocity_y;
            end else if (frame_pulse && active) begin
                if (age != 8'hff) age <= age + 1'b1;
                x <= clipped_x[19:0];
                y <= clipped_y[19:0];
                if (next_y >= BOTTOM) begin
                    side <= 2'd3;
                    active <= 1'b0;
                    triggered <= 1'b1;
                end else if (next_y <= TOP) begin
                    side <= 2'd2;
                    active <= 1'b0;
                    triggered <= 1'b1;
                end else if (next_x <= LEFT) begin
                    side <= 2'd0;
                    active <= 1'b0;
                    triggered <= 1'b1;
                end else if (next_x >= RIGHT) begin
                    side <= 2'd1;
                    active <= 1'b0;
                    triggered <= 1'b1;
                end
            end
        end
    end
endmodule
