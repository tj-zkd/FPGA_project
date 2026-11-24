`timescale 1ns / 1ps

// Draws 24 curve histories into a double-buffered half-resolution bitmap.
// The 28-pixel geometry includes dark texture margins; draw its 14-pixel core.
// Interleave midpoint stamps so adjacent 12-pixel samples form a continuous band.
// Collision uses half the 28-unit geometry width, plus the player hitbox.
module curve_laser_shared_render (
    input wire clk, reset_n, clear, frame_pulse,
    output reg [4:0] laser_index,
    output reg [5:0] read_offset,
    input wire selected_active,
    input wire [6:0] selected_count,
    input wire read_valid,
    input wire signed [19:0] read_x, read_y,
    input wire [9:0] scan_x, scan_y, player_x, player_y,
    input wire player_invincible,
    output wire draw, core,
    output reg hit,
    output wire busy
);
    localparam [2:0] CLEAR=0, IDLE=1, SELECT=2, DRAW=3, FETCH_POINT=4, PREP_POINT=5;
    localparam [15:0] LAST_ADDRESS=16'd43007;
    reg [2:0] state;
    reg [15:0] clear_address;
    reg [3:0] stamp_x, stamp_y;
    reg [6:0] remaining;
    reg midpoint_pass, previous_valid;
    reg signed [19:0] previous_x, previous_y;
    wire signed [20:0] mid_x_sum = $signed(previous_x) + $signed(read_x);
    wire signed [20:0] mid_y_sum = $signed(previous_y) + $signed(read_y);
    reg signed [19:0] draw_x, draw_y;
    (* ram_style = "block" *) reg bitmap_0 [0:43007];
    (* ram_style = "block" *) reg bitmap_1 [0:43007];
    // Separate coverage planes allow overlapping stamps to retain their bright core.
    (* ram_style = "block" *) reg core_0 [0:43007];
    (* ram_style = "block" *) reg core_1 [0:43007];
    reg core_pixel_0, core_pixel_1;
    reg display_bank, display_valid, render_complete;
    reg pixel_0, pixel_1, scan_valid_q, scan_bank_q;
    wire signed [15:0] scan_rx = $signed({1'b0,scan_x}) - 16'sd32;
    wire signed [15:0] scan_ry = $signed({1'b0,scan_y}) - 16'sd16;
    wire scan_valid = scan_rx >= 0 && scan_rx < 384 && scan_ry >= 0 && scan_ry < 448;
    wire [15:0] scan_addr = scan_ry[8:1] * 9'd192 + scan_rx[8:1];
    wire signed [15:0] px = ($signed(draw_x) >>> 7) - 16'sd16 - 16'sd7 + $signed({12'd0,stamp_x});
    wire signed [15:0] py = ($signed(draw_y) >>> 7) - 16'sd8 - 16'sd7 + $signed({12'd0,stamp_y});
    function [13:0] circle_row;
        input [3:0] row;
        begin
            case (row)
                0,13: circle_row = 14'b00001111110000;
                1,12: circle_row = 14'b00011111111000;
                2,11: circle_row = 14'b00111111111100;
                3,10: circle_row = 14'b01111111111110;
                4,5,6,7,8,9: circle_row = 14'b11111111111111;
                default: circle_row = 0;
            endcase
        end
    endfunction
    // Color-2 laser1 texture has a visible center occupying about half
    // of its 28-unit geometry; at half resolution use a 7-cell diameter.
    function [3:0] core_row_first;
        input [3:0] row;
        begin
            case (row)
                4,10: core_row_first = 6;
                5,9: core_row_first = 5;
                default: core_row_first = 4;
            endcase
        end
    endfunction
    function [3:0] core_row_last;
        input [3:0] row;
        begin
            case (row)
                4,10: core_row_last = 8;
                5,9: core_row_last = 9;
                default: core_row_last = 10;
            endcase
        end
    endfunction
    wire [13:0] stamp_row = circle_row(stamp_y);
    wire stamp_inside = stamp_x < 14 && stamp_row[stamp_x];
    wire signed [5:0] core_x = $signed({1'b0,stamp_x}) * 2 - 14;
    wire signed [5:0] core_y = $signed({1'b0,stamp_y}) * 2 - 14;
    wire core_inside = core_x * core_x + core_y * core_y <= 49;
    wire bright_inside = core_x * core_x + core_y * core_y <= 9;
    wire pixel_valid = px >= 0 && px < 192 && py >= 0 && py < 224;
    wire [15:0] pixel_addr = py[7:0] * 9'd192 + px[7:0];
    wire [10:0] player_center_x = {1'b0,player_x} + 11'd14;
    wire [10:0] player_center_y = {1'b0,player_y} + 11'd23;
    wire signed [15:0] player_rx = $signed({1'b0,player_center_x}) - 16'sd32;
    wire signed [15:0] player_ry = $signed({1'b0,player_center_y}) - 16'sd16;
    // The visible core is approximately 14 logical pixels wide. Use a
    // 10-pixel collision body plus the player's 1-pixel half-size. Compare
    // in logical pixels so collision does not inherit bitmap quantization.
    wire signed [20:0] collision_dx = $signed({1'b0,player_center_x}) - ($signed(draw_x) >>> 6);
    wire signed [20:0] collision_dy = $signed({1'b0,player_center_y}) - ($signed(draw_y) >>> 6);
    wire player_overlap = player_rx >= 0 && player_rx < 384 && player_ry >= 0 && player_ry < 448 &&
                          collision_dx * collision_dx + collision_dy * collision_dy <= 36;
    wire bitmap_write = state == CLEAR ||
        (state == DRAW && selected_active && read_valid && core_inside && pixel_valid);
    wire [15:0] bitmap_write_addr = state == CLEAR ? clear_address : pixel_addr;
    wire bitmap_write_data = state != CLEAR;
    assign draw = display_valid && scan_valid_q && (scan_bank_q ? pixel_1 : pixel_0);
    assign core = display_valid && scan_valid_q && (scan_bank_q ? core_pixel_1 : core_pixel_0);
    assign busy = state != IDLE;

    always @(posedge clk) begin
        scan_valid_q <= scan_valid;
        scan_bank_q <= display_bank;
        if (scan_valid && !display_bank) begin pixel_0 <= bitmap_0[scan_addr]; core_pixel_0 <= core_0[scan_addr]; end
        if (scan_valid && display_bank) begin pixel_1 <= bitmap_1[scan_addr]; core_pixel_1 <= core_1[scan_addr]; end
        if (bitmap_write && display_bank) bitmap_0[bitmap_write_addr] <= bitmap_write_data;
        if (bitmap_write && !display_bank) bitmap_1[bitmap_write_addr] <= bitmap_write_data;
        if (bitmap_write && (state == CLEAR || bright_inside)) begin
            if (display_bank) core_0[bitmap_write_addr] <= bitmap_write_data;
            else core_1[bitmap_write_addr] <= bitmap_write_data;
        end
    end
    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            state <= CLEAR; clear_address <= 0; laser_index <= 0; read_offset <= 0;
            stamp_x <= 0; stamp_y <= 0; remaining <= 0; hit <= 0;
            midpoint_pass <= 0; previous_valid <= 0; previous_x <= 0; previous_y <= 0;
            draw_x <= 0; draw_y <= 0;
            display_bank <= 0; display_valid <= 0; render_complete <= 0;
        end else if (clear) begin
            state <= CLEAR; clear_address <= 0; laser_index <= 0; read_offset <= 0;
            stamp_x <= 0; stamp_y <= 0; remaining <= 0; hit <= 0;
            midpoint_pass <= 0; previous_valid <= 0; previous_x <= 0; previous_y <= 0;
            draw_x <= 0; draw_y <= 0;
            display_bank <= 0; display_valid <= 0; render_complete <= 0;
        end else begin
            case (state)
                CLEAR: begin
                    if (clear_address == LAST_ADDRESS) begin
                        clear_address <= 0;
                        if (remaining != 0) begin remaining <= 0; state <= SELECT; end
                        else state <= IDLE;
                    end else clear_address <= clear_address + 1'b1;
                end
                IDLE: if (frame_pulse) begin
                    if (render_complete) begin
                        display_bank <= ~display_bank;
                        display_valid <= 1;
                        render_complete <= 0;
                    end
                    state <= CLEAR; clear_address <= 0; laser_index <= 0;
                    read_offset <= 0; stamp_x <= 0; stamp_y <= 0;
                    remaining <= 1; hit <= 0;
                end
                SELECT: begin
                    if (selected_active && selected_count != 0) begin
                        remaining <= selected_count > 64 ? 64 : selected_count;
                        read_offset <= 0; stamp_x <= core_row_first(4); stamp_y <= 4;
                        midpoint_pass <= 0; previous_valid <= 0; state <= FETCH_POINT;
                    end else if (laser_index == 23) begin
                        remaining <= 0; render_complete <= 1; state <= IDLE;
                    end else laser_index <= laser_index + 1'b1;
                end
                FETCH_POINT: state <= PREP_POINT;
                // Synchronous history BRAM data is stable in this state.
                // Registering the selected point breaks the BRAM-to-bitmap
                // path before coordinate offsets and address generation.
                PREP_POINT: begin
                    if (midpoint_pass) begin
                        draw_x <= mid_x_sum >>> 1;
                        draw_y <= mid_y_sum >>> 1;
                    end else begin
                        draw_x <= read_x;
                        draw_y <= read_y;
                    end
                    state <= DRAW;
                end
                DRAW: begin
                    if (selected_active && read_valid && stamp_y == 4 &&
                        stamp_x == core_row_first(4) && !player_invincible && player_overlap)
                        hit <= 1;
                    if (stamp_x == core_row_last(stamp_y)) begin
                        stamp_x <= core_row_first(stamp_y + 1'b1);
                        if (stamp_y == 10) begin
                            stamp_y <= 4;
                            stamp_x <= core_row_first(4);
                            if (!midpoint_pass && previous_valid) begin
                                midpoint_pass <= 1;
                                stamp_x <= core_row_first(4); stamp_y <= 4;
                                state <= PREP_POINT;
                            end else if (remaining <= 1) begin
                                midpoint_pass <= 0; previous_valid <= 0;
                                remaining <= 0;
                                if (laser_index == 23) begin render_complete <= 1; state <= IDLE; end
                                else begin laser_index <= laser_index + 1'b1; state <= SELECT; end
                            end else begin
                                previous_x <= read_x; previous_y <= read_y; previous_valid <= 1;
                                midpoint_pass <= 0; remaining <= remaining - 1'b1; read_offset <= read_offset + 1'b1; state <= FETCH_POINT;
                            end
                        end else stamp_y <= stamp_y + 1'b1;
                    end else stamp_x <= stamp_x + 1'b1;
                end
                default: state <= CLEAR;
            endcase
        end
    end
endmodule
