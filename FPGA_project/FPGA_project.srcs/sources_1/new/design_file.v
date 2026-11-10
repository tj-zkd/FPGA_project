`timescale 1ns / 1ps
// AX7020 Touhou-style game: 1920x1080p30 HDMI; centered 2x game scene.
module design_file(
 inout wire [53:0] FIXED_IO_mio,
 inout wire FIXED_IO_ps_clk,FIXED_IO_ps_porb,FIXED_IO_ps_srstb,
 inout wire [14:0] DDR_addr,
 inout wire [2:0] DDR_ba,
 inout wire DDR_cas_n,DDR_ck_n,DDR_ck_p,DDR_cke,DDR_cs_n,
 inout wire [3:0] DDR_dm,
 inout wire [31:0] DDR_dq,
 inout wire [3:0] DDR_dqs_n,DDR_dqs_p,
 inout wire DDR_odt,DDR_ras_n,DDR_reset_n,DDR_we_n,
 inout wire FIXED_IO_ddr_vrn,FIXED_IO_ddr_vrp,
 input wire sys_clk,
 input wire [3:0] key_n,
 output wire hdmi_oen,
 output wire TMDS_clk_p, TMDS_clk_n,
 output wire [2:0] TMDS_data_p, TMDS_data_n
);
 wire [7:0] ps_word;
 uart_ps_wrapper ps(.FIXED_IO_0_mio(FIXED_IO_mio),
 .FIXED_IO_0_ps_clk(FIXED_IO_ps_clk),.FIXED_IO_0_ps_porb(FIXED_IO_ps_porb),
 .FIXED_IO_0_ps_srstb(FIXED_IO_ps_srstb),
 .FIXED_IO_0_ddr_vrn(FIXED_IO_ddr_vrn),.FIXED_IO_0_ddr_vrp(FIXED_IO_ddr_vrp),
 .DDR_addr(DDR_addr),.DDR_ba(DDR_ba),.DDR_cas_n(DDR_cas_n),
 .DDR_ck_n(DDR_ck_n),.DDR_ck_p(DDR_ck_p),.DDR_cke(DDR_cke),.DDR_cs_n(DDR_cs_n),
 .DDR_dm(DDR_dm),.DDR_dq(DDR_dq),.DDR_dqs_n(DDR_dqs_n),.DDR_dqs_p(DDR_dqs_p),
 .DDR_odt(DDR_odt),.DDR_ras_n(DDR_ras_n),.DDR_reset_n(DDR_reset_n),.DDR_we_n(DDR_we_n),
 .ps_keys(ps_word));
 wire pclk, sclk, game_clk, locked;
 video_clock clocks(.clk_in1(sys_clk), .reset(1'b0),
   .clk_out1(pclk), .clk_out2(sclk), .clk_out3(game_clk), .locked(locked));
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

 // Synchronize active-low board buttons, then require 5 ms stable state.
 (* ASYNC_REG="TRUE" *) reg [3:0] key_meta=4'hf, key_sync=4'hf;
 reg [3:0] keys=0;
 reg [18:0] debounce[0:3];
 integer k;
 initial for(k=0;k<4;k=k+1) debounce[k]=0;
 always @(posedge pclk) begin
   key_meta<=key_n; key_sync<=key_meta;
   for(k=0;k<4;k=k+1) begin
     if(!ready[2]) begin keys[k]<=0; debounce[k]<=0; end
     else if(keys[k]==!key_sync[k]) debounce[k]<=0;
     else if(debounce[k]==19'd371249) begin keys[k]<=!key_sync[k]; debounce[k]<=0; end
     else debounce[k]<=debounce[k]+1'b1;
   end
 end
 // KEY1 up, KEY2 down, KEY3 left, KEY4 right.
 wire board_start=keys[2] && keys[3];
 wire [4:0] uart_keys;
 wire start=board_start || uart_keys[4];
 // Center a 2x scaled 640x480 game in the 1920x1080 HDMI raster.
 wire inside=x>=320 && x<1600 && y>=60 && y<1020;
 wire [11:0] gx=(x-12'd320)>>1, gy=(y-12'd60)>>1;
 wire [11:0] game_rgb;
 (* ASYNC_REG="TRUE" *) reg [2:0] game_ready=0;
 always @(posedge game_clk or negedge locked)
   if(!locked) game_ready<=0; else game_ready<={game_ready[1:0],1'b1};
 ps_keyboard keyboard(.clk(game_clk),.reset_n(game_ready[2]),
 .ps_word(ps_word[5:0]),.keys(uart_keys));
 touhou_core game(.pixel_clk(game_clk),.reset_n(game_ready[2]),
   .scan_x(gx[9:0]),.scan_y(gy[9:0]),.scan_en(de && inside),.scan_vs(vs),
   .i_btn_up(keys[0] || uart_keys[0]),.i_btn_down(keys[1] || uart_keys[1]),
   .i_btn_left((keys[2] && !board_start) || uart_keys[2]),.i_btn_right((keys[3] && !board_start) || uart_keys[3]),
   .i_btn_start(start),.vga_data_pin(game_rgb));
 // Core runs at half pixel clock: four core stages = eight HDMI pixels.
 // Clocks are phase-related MMCM outputs; STA checks both crossing directions.
 reg [7:0] hs_d=0,vs_d=0,de_d=0,inside_d=0;
 always @(posedge pclk) begin
   hs_d<={hs_d[6:0],hs}; vs_d<={vs_d[6:0],vs};
   de_d<={de_d[6:0],de}; inside_d<={inside_d[6:0],inside};
 end
 wire [23:0] rgb=inside_d[7] ? {game_rgb[11:8],game_rgb[11:8],game_rgb[7:4],game_rgb[7:4],game_rgb[3:0],game_rgb[3:0]} : 24'b0;
 rgb2dvi_0 encoder(
   .TMDS_Clk_p(TMDS_clk_p), .TMDS_Clk_n(TMDS_clk_n),
   .TMDS_Data_p(TMDS_data_p), .TMDS_Data_n(TMDS_data_n),
   .oen(hdmi_oen), .aRst_n(ready[2]),
   .vid_pData(rgb), .vid_pVDE(de_d[7]),
   .vid_pHSync(hs_d[7]), .vid_pVSync(vs_d[7]), .PixelClk(pclk), .SerialClk(sclk));
endmodule
