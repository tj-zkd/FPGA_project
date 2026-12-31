`timescale 1ns / 1ps

// Draws 24 curve histories into a double-buffered 384x448 bitmap.
// The 28-pixel geometry includes dark texture margins; draw its 14-pixel core.
// Interleave midpoint stamps so adjacent 12-pixel samples form a continuous band.
// Collision uses half the 28-unit geometry width, plus the player hitbox.
module curve_laser_shared_render #(parameter DDR_VIDEO=0)(input [15:0] copy_addr,input [19:0] hp_pixel,output [7:0] laser_copy,
    input wire clk, reset_n, clear, frame_pulse,
    output reg [4:0] laser_index,
    output reg [5:0] read_offset,
    input wire selected_active,
    input wire [6:0] selected_count,
    input wire read_valid,
    input wire signed [19:0] read_x, read_y,
    input wire [9:0] scan_x, scan_y, player_x, player_y,
    input wire [6:0] player_fx,player_fy,
    input wire player_invincible,
    output wire draw, core,
    output reg hit, graze,
    output wire busy
);
    localparam [2:0] CLEAR=0, IDLE=1, SELECT=2, DRAW=3, FETCH_POINT=4, PREP_POINT=5;
    localparam [15:0] LAST_ADDRESS=16'd43007;
    reg [2:0] state;
    reg [15:0] clear_address;
    reg [3:0] stamp_x, stamp_y;
    reg [6:0] remaining;
    reg [1:0] laser_graze_age[0:23];
    reg laser_graze_seen;
    integer cg;
    reg midpoint_pass, previous_valid;
    reg signed [19:0] previous_x, previous_y;
    wire signed [20:0] mid_x_sum = $signed(previous_x) + $signed(read_x);
    wire signed [20:0] mid_y_sum = $signed(previous_y) + $signed(read_y);
    reg signed [19:0] draw_x, draw_y;
    reg display_bank,display_valid,render_complete;
    reg scan_valid_q,scan_bank_q;
    reg [1:0] scan_lane;
    wire [3:0] body_pixels,core_pixels;
    wire signed [15:0] scan_rx = $signed({1'b0,scan_x}) - 16'sd32;
    wire signed [15:0] scan_ry = $signed({1'b0,scan_y}) - 16'sd16;
    wire scan_valid = scan_rx >= 0 && scan_rx < 384 && scan_ry >= 0 && scan_ry < 448;
    wire [15:0] scan_addr = scan_ry[8:1] * 9'd192 + scan_rx[8:1];
    // One 2x2 group per cycle, with separate coverage for every pixel.
    // Local offsets span -8..7 so both ends of a radius-seven disk fit.
    wire signed [15:0] x0=($signed(draw_x)>>>6)-16'sd32;
    wire signed [15:0] y0=($signed(draw_y)>>>6)-16'sd16;
    wire [10:0] player_center_x = {1'b0,player_x} + 11'd14;
    wire [10:0] player_center_y = {1'b0,player_y} + 11'd23;
    wire signed [15:0] player_rx = $signed({1'b0,player_center_x}) - 16'sd32;
    wire signed [15:0] player_ry = $signed({1'b0,player_center_y}) - 16'sd16;
    // Test the player against the segment connecting consecutive samples,
    // instead of disconnected circles at the sample locations. Positions are Q6;
    // card 2 curve samples travel 12 logical units per frame. The current
    // 7-unit collision body uses the player's 0.75-pixel radius.
    wire signed [20:0] segment_dx=$signed(previous_x)-$signed(read_x);
    wire signed [20:0] segment_dy=$signed(previous_y)-$signed(read_y);
    wire signed [21:0] player_dx=$signed({1'b0,player_center_x,player_fx})-($signed(read_x)<<<1);
    wire signed [21:0] player_dy=$signed({1'b0,player_center_y,player_fy})-($signed(read_y)<<<1);
    wire signed [43:0] segment_cross=$signed(player_dx)*$signed(segment_dy)-$signed(player_dy)*$signed(segment_dx);
    wire signed [43:0] segment_dot=$signed(player_dx)*$signed(segment_dx)+$signed(player_dy)*$signed(segment_dy);
    wire signed [42:0] segment_len2=$signed(segment_dx)*$signed(segment_dx)+$signed(segment_dy)*$signed(segment_dy);
    wire player_overlap = previous_valid && read_offset >= 2 && !midpoint_pass &&
                          player_rx >= 0 && player_rx < 384 && player_ry >= 0 && player_ry < 448 &&
                          segment_cross >= -44'sd417792 && segment_cross <= 44'sd417792 &&
                          segment_dot >= (segment_len2*3) - 44'sd73728 && segment_dot <= (segment_len2*5) + 44'sd73728;
    wire player_near_laser = previous_valid && read_offset >= 2 && !midpoint_pass &&
                          player_rx >= 0 && player_rx < 384 && player_ry >= 0 && player_ry < 448 &&
                          segment_cross >= -44'sd1916928 && segment_cross <= 44'sd1916928 &&
                          segment_dot >= (segment_len2*3) - 44'sd1572864 && segment_dot <= (segment_len2*5) + 44'sd1572864;
    assign draw=display_valid && scan_valid_q && body_pixels[scan_lane];
    assign core=display_valid && scan_valid_q && core_pixels[scan_lane];
    assign busy=state!=IDLE;
    always @(posedge clk)begin
        scan_valid_q<=scan_valid;
        scan_bank_q<=display_bank;
        scan_lane<={scan_ry[0],scan_rx[0]};
    end
    genvar l;
    generate for(l=0;l<4;l=l+1)begin:lanes
        localparam [1:0] LANE=l;
        wire [1:0] delta=LANE^{y0[0],x0[0]};
        wire signed [5:0] dx=$signed({1'b0,stamp_x,delta[0]})-6'sd14;
        wire signed [5:0] dy=$signed({1'b0,stamp_y,delta[1]})-6'sd14;
        wire signed [15:0] px=x0+dx,py=y0+dy;
        wire [8:0] radius2=dx*dx+dy*dy;
        wire in_bounds=px>=0 && px<384 && py>=0 && py<448;
        wire paint=state==DRAW && selected_active && read_valid && in_bounds;
        wire [15:0] addr=state==CLEAR ? clear_address : py[8:1]*16'd192+px[8:1];
        if(DDR_VIDEO)begin: single_render
            (* ram_style="block" *) reg body[0:43007],bright[0:43007];
            reg bq,cq;
            always @(posedge clk)begin
              if(state==CLEAR || (paint && radius2<=49))body[addr]<=state!=CLEAR;
              if(state==CLEAR || (paint && radius2<=9))bright[addr]<=state!=CLEAR;
              bq<=body[copy_addr];cq<=bright[copy_addr];
            end
            assign laser_copy[l]=bq;assign laser_copy[l+4]=cq;
            assign body_pixels[l]=hp_pixel[12+l];assign core_pixels[l]=hp_pixel[16+l];
        end else begin: legacy
        (* ram_style="block" *) reg body0[0:43007],body1[0:43007];
        (* ram_style="block" *) reg core0[0:43007],core1[0:43007];
        reg b0,b1,c0,c1;
        always @(posedge clk)begin
            if(scan_valid && !display_bank)begin b0<=body0[scan_addr];c0<=core0[scan_addr];end
            if(scan_valid && display_bank)begin b1<=body1[scan_addr];c1<=core1[scan_addr];end
            if(state==CLEAR || (paint && radius2<=49))begin
                if(display_bank)body0[addr]<=state!=CLEAR;
                else body1[addr]<=state!=CLEAR;
            end
            // Concurrent beam coverage must never erase another bright core.
            if(state==CLEAR || (paint && radius2<=9))begin
                if(display_bank)core0[addr]<=state!=CLEAR;
                else core1[addr]<=state!=CLEAR;
            end
        end
        assign body_pixels[l]=scan_bank_q ? b1 : b0;
        assign core_pixels[l]=scan_bank_q ? c1 : c0;
        end
    end endgenerate
    // The read address now drives synchronous history BRAM. Reset its controller synchronously.
    always @(posedge clk) begin
        if (!reset_n) begin
            state <= CLEAR; clear_address <= 0; laser_index <= 0; read_offset <= 0;
            graze <= 0; laser_graze_seen <= 0;
            for(cg=0;cg<24;cg=cg+1)laser_graze_age[cg]<=0;
            stamp_x <= 0; stamp_y <= 0; remaining <= 0; hit <= 0;
            midpoint_pass <= 0; previous_valid <= 0; previous_x <= 0; previous_y <= 0;
            draw_x <= 0; draw_y <= 0;
            display_bank <= 0; display_valid <= 0; render_complete <= 0;
        end else if (clear) begin
            state <= CLEAR; clear_address <= 0; laser_index <= 0; read_offset <= 0;
            graze <= 0; laser_graze_seen <= 0;
            for(cg=0;cg<24;cg=cg+1)laser_graze_age[cg]<=0;
            stamp_x <= 0; stamp_y <= 0; remaining <= 0; hit <= 0;
            midpoint_pass <= 0; previous_valid <= 0; previous_x <= 0; previous_y <= 0;
            draw_x <= 0; draw_y <= 0;
            display_bank <= 0; display_valid <= 0; render_complete <= 0;
        end else begin
            graze <= 0;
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
                        read_offset <= 0; stamp_x <= 3; stamp_y <= 3;
                        midpoint_pass <= 0; previous_valid <= 0; laser_graze_seen <= 0; state <= FETCH_POINT;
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
                    if (selected_active && read_valid && stamp_y == 3 &&
                        stamp_x == 3 && !player_invincible && player_overlap)
                        hit <= 1;
                    if (selected_active && read_valid && stamp_y == 3 &&
                        stamp_x == 3 && player_near_laser && !player_overlap && !laser_graze_seen) begin
                        laser_graze_seen <= 1;
                        if(laser_graze_age[laser_index]==0)graze<=1;
                        laser_graze_age[laser_index] <= laser_graze_age[laser_index]==2 ? 0 : laser_graze_age[laser_index]+1'b1;
                    end
                    if (stamp_x == 10) begin
                        stamp_x <= 3;
                        if (stamp_y == 10) begin
                            stamp_y <= 3;
                            stamp_x <= 3;
                            if (!midpoint_pass && previous_valid) begin
                                midpoint_pass <= 1;
                                stamp_x <= 3; stamp_y <= 3;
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
