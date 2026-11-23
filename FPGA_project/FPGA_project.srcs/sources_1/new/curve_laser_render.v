`timescale 1ns / 1ps

// Serial bitmap renderer for one curve_laser_motion history. It clears and
// redraws the playfield each frame, using overlapping square stamps. Width is
// limited to 63 pixels. The caller can use busy to detect a missed deadline.
module curve_laser_render (
    input wire clk,
    input wire reset_n,
    input wire clear,
    input wire frame_pulse,
    input wire active,
    input wire [6:0] point_count,
    input wire [9:0] width,
    output reg [5:0] read_offset,
    input wire read_valid,
    input wire signed [19:0] read_x, read_y,
    input wire [9:0] scan_x, scan_y,
    input wire [9:0] player_x, player_y,
    input wire player_invincible,
    output wire draw,
    output reg hit,
    output wire busy
);
    localparam [1:0] CLEAR=0, IDLE=1, DRAW=2;
    localparam [17:0] LAST_ADDRESS = 18'd172031;
    reg [1:0] state;
    reg [17:0] clear_address;
    reg [5:0] stamp_x, stamp_y;
    reg [5:0] stamp_width;
    reg [6:0] remaining;
    (* ram_style = "block" *) reg bitmap [0:172031];
    reg pixel;
    wire signed [15:0] relative_scan_x = $signed({1'b0,scan_x}) - 16'sd32;
    wire signed [15:0] relative_scan_y = $signed({1'b0,scan_y}) - 16'sd16;
    wire scan_valid = relative_scan_x >= 0 && relative_scan_x < 384 &&
                      relative_scan_y >= 0 && relative_scan_y < 448;
    wire [17:0] scan_address = relative_scan_y[8:0] * 10'd384 + relative_scan_x[8:0];
    wire signed [15:0] center_x = $signed(read_x) >>> 6;
    wire signed [15:0] center_y = $signed(read_y) >>> 6;
    wire signed [15:0] pixel_x = center_x - $signed({10'd0,stamp_width >> 1}) + $signed({10'd0,stamp_x});
    wire signed [15:0] pixel_y = center_y - $signed({10'd0,stamp_width >> 1}) + $signed({10'd0,stamp_y});
    wire signed [15:0] rel_x = pixel_x - 16'sd32;
    wire signed [15:0] rel_y = pixel_y - 16'sd16;
    wire pixel_valid = rel_x >= 0 && rel_x < 384 && rel_y >= 0 && rel_y < 448;
    wire [17:0] pixel_address = rel_y[8:0] * 10'd384 + rel_x[8:0];
    wire signed [15:0] hit_x = $signed({1'b0,player_x}) + 16'sd14;
    wire signed [15:0] hit_y = $signed({1'b0,player_y}) + 16'sd23;
    assign busy = state != IDLE;
    assign draw = state != CLEAR && pixel;

    always @(posedge clk) begin
        if (scan_valid) pixel <= bitmap[scan_address];
        else pixel <= 1'b0;
        if (state == CLEAR) bitmap[clear_address] <= 1'b0;
        else if (state == DRAW && active && read_valid && pixel_valid)
            bitmap[pixel_address] <= 1'b1;
    end

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            state <= CLEAR; clear_address <= 0; read_offset <= 0;
            stamp_x <= 0; stamp_y <= 0; stamp_width <= 0; remaining <= 0; hit <= 0;
        end else if (clear) begin
            state <= CLEAR; clear_address <= 0; read_offset <= 0;
            stamp_x <= 0; stamp_y <= 0; remaining <= 0; hit <= 0;
        end else begin
            case (state)
                CLEAR: begin
                    if (clear_address == LAST_ADDRESS) begin
                        clear_address <= 0;
                        if (active && remaining != 0 && stamp_width != 0) state <= DRAW;
                        else state <= IDLE;
                    end else clear_address <= clear_address + 1'b1;
                end
                IDLE: if (frame_pulse) begin
                    state <= CLEAR;
                    clear_address <= 0;
                    read_offset <= 0;
                    stamp_x <= 0; stamp_y <= 0;
                    stamp_width <= width > 63 ? 6'd63 : width[5:0];
                    remaining <= point_count > 64 ? 7'd64 : point_count;
                    hit <= 0;
                end
                DRAW: begin
                    if (active && read_valid && pixel_valid && !player_invincible &&
                        pixel_x == hit_x && pixel_y == hit_y) hit <= 1'b1;
                    if (stamp_x + 1'b1 == stamp_width) begin
                        stamp_x <= 0;
                        if (stamp_y + 1'b1 == stamp_width) begin
                            stamp_y <= 0;
                            if (remaining <= 1) begin
                                remaining <= 0;
                                state <= IDLE;
                            end else begin
                                remaining <= remaining - 1'b1;
                                read_offset <= read_offset + 1'b1;
                            end
                        end else stamp_y <= stamp_y + 1'b1;
                    end else stamp_x <= stamp_x + 1'b1;
                end
                default: state <= CLEAR;
            endcase
        end
    end
endmodule
