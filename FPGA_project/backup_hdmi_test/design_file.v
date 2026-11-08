`timescale 1ns / 1ps
// AX7020 HDMI dynamic RGB gradient: 1920x1080p30 (74.25 MHz).
module design_file(
 input wire sys_clk,
 output wire hdmi_oen,
 output wire TMDS_clk_p, TMDS_clk_n,
 output wire [2:0] TMDS_data_p, TMDS_data_n
);
 wire pclk, sclk, locked;
 video_clock clocks(.clk_in1(sys_clk), .reset(1'b0),
   .clk_out1(pclk), .clk_out2(sclk), .locked(locked));
 // Asynchronous assertion, synchronous reset release in the pixel domain.
 (* ASYNC_REG="TRUE" *) reg [2:0] ready = 0;
 always @(posedge pclk or negedge locked)
   if (!locked) ready <= 0; else ready <= {ready[1:0],1'b1};
 reg [11:0] x = 0, y = 0;
 reg [7:0] phase = 0;
 always @(posedge pclk) begin
   if (!ready[2]) begin x<=0; y<=0; phase<=0; end
   else if (x==2199) begin
     x<=0;
     if (y==1124) begin y<=0; phase<=phase+1'b1; end
     else y<=y+1'b1;
   end else x<=x+1'b1;
 end
 // Active video followed by front porch, positive sync, and back porch.
 wire de = ready[2] && x<1920 && y<1080;
 wire hs = x>=2008 && x<2052;
 wire vs = y>=1084 && y<1089;
 function [34:0] glyph;
 input [7:0] ch;
 begin
 case(ch)
 8'd48: glyph=35'b01110100011001110101110011000101110; // 0
 8'd49: glyph=35'b00100011000010000100001000010001110; // 1
 8'd50: glyph=35'b01110100010000100010001000100011111; // 2
 8'd51: glyph=35'b11110000010000101110000010000111110; // 3
 8'd52: glyph=35'b00010001100101010010111110001000010; // 4
 8'd53: glyph=35'b11111100001000011110000010000111110; // 5
 8'd54: glyph=35'b01110100001000011110100011000101110; // 6
 8'd55: glyph=35'b11111000010001000100010000100001000; // 7
 8'd56: glyph=35'b01110100011000101110100011000101110; // 8
 8'd57: glyph=35'b01110100011000101111000010000101110; // 9
 8'd65: glyph=35'b01110100011000111111100011000110001; // A
 8'd66: glyph=35'b11110100011000111110100011000111110; // B
 8'd67: glyph=35'b01111100001000010000100001000001111; // C
 8'd68: glyph=35'b11110100011000110001100011000111110; // D
 8'd69: glyph=35'b11111100001000011110100001000011111; // E
 8'd70: glyph=35'b11111100001000011110100001000010000; // F
 8'd71: glyph=35'b01111100001000010111100011000101111; // G
 8'd72: glyph=35'b10001100011000111111100011000110001; // H
 8'd73: glyph=35'b01110001000010000100001000010001110; // I
 8'd77: glyph=35'b10001110111010110101100011000110001; // M
 8'd80: glyph=35'b11110100011000111110100001000010000; // P
 8'd82: glyph=35'b11110100011000111110101001001010001; // R
 8'd83: glyph=35'b01111100001000001110000010000111110; // S
 8'd84: glyph=35'b11111001000010000100001000010000100; // T
 8'd88: glyph=35'b10001100010101000100010101000110001; // X
 8'd90: glyph=35'b11111000010001000100010001000011111; // Z
 default: glyph=35'b0;
 endcase
 end
 endfunction
 function [7:0] hexchar;
 input [3:0] value;
 begin hexchar=(value<10)?(8'd48+value):(8'd65+value-10); end
 endfunction
 // 5x7 glyphs enlarged 8x, in 64x64 character cells.
 localparam [127:0] LINE0="HDMI TEST       ";
 localparam [127:0] LINE1="1920X1080 30HZ  ";
 localparam [127:0] LINE2="AX7020 FPGA     ";
 localparam [127:0] LINE3="FRAME HEX       ";
 wire [11:0] tx=x-12'd64, ty=y-12'd64;
 wire [3:0] column=tx[9:6];
 reg [7:0] character;
 always @* begin
   character=8'd32;
   case(ty[8:6])
    0: character=LINE0[127-column*8 -: 8];
    1: character=LINE1[127-column*8 -: 8];
    2: character=LINE2[127-column*8 -: 8];
    3: begin
      character=LINE3[127-column*8 -: 8];
      if(column==10) character=hexchar(phase[7:4]);
      if(column==11) character=hexchar(phase[3:0]);
    end
   endcase
 end
 wire [34:0] bitmap=glyph(character);
 wire ink= x>=64 && x<1088 && y>=64 && y<320 &&
           tx[5:3]<5 && ty[5:3]<7 &&
           bitmap[34-(ty[5:3]*5+tx[5:3])];
 // Dark text panel, white border, moving gradient below.
 wire panel=x>=40 && x<1120 && y>=40 && y<344;
 wire border=x<8 || x>=1912 || y<8 || y>=1072;
 wire [7:0] red = ink || border ? 8'hff : panel ? 8'h08 : (x[10:3]+phase);
 wire [7:0] green = ink || border ? 8'hff : panel ? 8'h10 : (y[10:3]+phase);
 wire [7:0] blue = ink || border ? 8'hff : panel ? 8'h20 : (x[10:3]^y[10:3]^phase);
 rgb2dvi_0 encoder(
   .TMDS_Clk_p(TMDS_clk_p), .TMDS_Clk_n(TMDS_clk_n),
   .TMDS_Data_p(TMDS_data_p), .TMDS_Data_n(TMDS_data_n),
   .oen(hdmi_oen), .aRst_n(ready[2]),
   .vid_pData({red,green,blue}), .vid_pVDE(de),
   .vid_pHSync(hs), .vid_pVSync(vs), .PixelClk(pclk), .SerialClk(sclk));
endmodule
