`timescale 1ns / 1ps
// AX7020 Touhou-style game: 1280x720p60 HDMI; centered 1.5x game scene.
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
 wire pclk, sclk, unused_game_clk, locked;
 wire game_clk = pclk;
 video_clock clocks(.clk_in1(sys_clk), .reset(1'b0),
   .clk_out1(pclk), .clk_out2(sclk), .clk_out3(unused_game_clk), .locked(locked));
 // Asynchronous assertion, synchronous reset release in the pixel domain.
 (* ASYNC_REG="TRUE" *) reg [2:0] ready = 0;
 always @(posedge pclk or negedge locked)
   if (!locked) ready <= 0; else ready <= {ready[1:0],1'b1};
 reg [11:0] x = 0, y = 0;
 // Incremental exact 2/3 scaling.  The previous constant dividers sat in
 // front of every game pixel path; a modulo-three phase plus an accumulator
 // produces the identical floor(2*coordinate/3) sequence with no divider.
 reg [9:0] gx_acc = 0, gy_acc = 0;
 reg [1:0] x_scale_phase = 0, y_scale_phase = 0;
 always @(posedge pclk) begin
   if (!ready[2]) begin
     x<=0; y<=0; gx_acc<=0; gy_acc<=0;
     x_scale_phase<=0; y_scale_phase<=0;
   end else begin
     if (x==1649) begin
       x<=0;
       gx_acc<=0; x_scale_phase<=0;
       if (y==749) begin
         y<=0; gy_acc<=0; y_scale_phase<=0;
       end else begin
         y<=y+1'b1;
         if (y_scale_phase==0) y_scale_phase<=1;
         else if (y_scale_phase==1) begin y_scale_phase<=2; gy_acc<=gy_acc+1'b1; end
         else begin y_scale_phase<=0; gy_acc<=gy_acc+1'b1; end
       end
     end else begin
       x<=x+1'b1;
       if (x==159) begin gx_acc<=0; x_scale_phase<=0; end
       else if (x>=160 && x<1120) begin
         if (x_scale_phase==0) x_scale_phase<=1;
         else if (x_scale_phase==1) begin x_scale_phase<=2; gx_acc<=gx_acc+1'b1; end
         else begin x_scale_phase<=0; gx_acc<=gx_acc+1'b1; end
       end
     end
   end
 end
 // Active video followed by front porch, positive sync, and back porch.
 wire de = ready[2] && x<1280 && y<720;
 wire hs = x>=1390 && x<1430;
 wire vs = y>=725 && y<730;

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
 wire [5:0] uart_keys;
 wire start=board_start || uart_keys[4];
 // Scale the 640x480 logical scene by 3/2, centered at x=160.
 // The game renderer runs at PixelClk so every output pixel has a valid sample.
 wire in_view = x>=160 && x<1120 && y<720;
 wire [9:0] gx = gx_acc, gy = gy_acc;
 wire [11:0] game_rgb;
 (* ASYNC_REG="TRUE" *) reg [2:0] game_ready=0;
 always @(posedge game_clk or negedge locked)
   if(!locked) game_ready<=0; else game_ready<={game_ready[1:0],1'b1};
 ps_keyboard #(.TIMEOUT_CYCLES(22265625)) keyboard(.clk(game_clk),.reset_n(game_ready[2]),
 .ps_word(ps_word[6:0]),.keys(uart_keys));
 touhou_core game(.pixel_clk(game_clk),.reset_n(game_ready[2]),
   .scan_x(gx),.scan_y(gy),.scan_en(de && in_view),.scan_vs(vs),
   .i_btn_up(keys[0] || uart_keys[0]),.i_btn_down(keys[1] || uart_keys[1]),
   .i_btn_left((keys[2] && !board_start) || uart_keys[2]),.i_btn_right((keys[3] && !board_start) || uart_keys[3]),
   .i_btn_start(start),.i_btn_slow(uart_keys[5]),.vga_data_pin(game_rgb));
 // The game core and video pipeline share the pixel clock and four stages.
 reg [3:0] hs_d=0,vs_d=0,de_d=0,view_d=0;
 always @(posedge pclk) begin
   hs_d<={hs_d[2:0],hs}; vs_d<={vs_d[2:0],vs};
   de_d<={de_d[2:0],de}; view_d<={view_d[2:0],in_view};
 end
 wire [23:0] rgb=view_d[3] ? {game_rgb[11:8],game_rgb[11:8],game_rgb[7:4],game_rgb[7:4],game_rgb[3:0],game_rgb[3:0]} : 24'b0;
 rgb2dvi_0 encoder(
   .TMDS_Clk_p(TMDS_clk_p), .TMDS_Clk_n(TMDS_clk_n),
   .TMDS_Data_p(TMDS_data_p), .TMDS_Data_n(TMDS_data_n),
   .oen(hdmi_oen), .aRst_n(ready[2]),
   .vid_pData(rgb), .vid_pVDE(de_d[3]),
   .vid_pHSync(hs_d[3]), .vid_pVSync(vs_d[3]), .PixelClk(pclk), .SerialClk(sclk));
endmodule
