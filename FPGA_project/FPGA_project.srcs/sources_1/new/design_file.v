`timescale 1ns / 1ps
// AX7020 Touhou-style game: 640x480p60 HDMI via uart_ps block design.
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
 wire sample_ce,paused; wire [31:0] pcm; wire [5:0] sound_events; wire pclk, reset_n, hs, vs, de;
 wire game_clk = pclk;
 wire [23:0] rgb;
 reg [3:0] hs_d=0,vs_d=0,de_d=0;
 wire rot_start;
 wire [15:0] rot_angle;
 wire rot_done;
 wire [31:0] rot_result;
 wire [17:0] mac_x_A;
 wire [17:0] mac_x_B;
 wire [47:0] mac_x_C;
 wire [47:0] mac_x_P;
 wire [17:0] mac_y_A;
 wire [17:0] mac_y_B;
 wire [47:0] mac_y_C;
 wire [47:0] mac_y_P;
 wire [31:0] araddr;
 wire arvalid;
 wire arready;
 wire [63:0] rdata;
 wire rvalid;
 wire rlast;
 wire [1:0] rresp;
 wire rready;
 // No HP reads until the PS loader has initialized DDR and the service is publishing.
 (* ASYNC_REG="TRUE" *) reg [1:0] heartbeat_sync=0;
 reg textures_ready=0;
 always @(posedge pclk) begin
  heartbeat_sync<={heartbeat_sync[0],ps_word[5]};
  if(!reset_n) textures_ready<=0;
  else if(heartbeat_sync[1]) textures_ready<=1;
 end
 wire [31:0] h_araddr,h_awaddr;
 wire h_arvalid,h_arready,h_rvalid,h_rlast,h_awvalid,h_awready,h_wvalid,h_wready,h_wlast,h_bvalid;
 wire [1:0] h_rresp,h_bresp;
 wire [63:0] h_rdata,h_wdata;
 wire [15:0] rv_addr;
 wire [31:0] rv_wr,rv_rd;
 wire [3:0] rv_we;
 wire rv_en,rv_ready,rv_consume;
 wire [7:0] rv_count;
 wire [10:0] rv_snapshot;
 uart_ps_wrapper ps(.loader_addr(rv_addr),.loader_din(rv_wr),.loader_dout(rv_rd),.loader_en(rv_en),.loader_we(rv_we),.loader_rst(),.loader_clk(),.rot_start(rot_start),
 .rot_angle(rot_angle),
 .rot_done(rot_done),
 .rot_result(rot_result),
 .mac_x_A(mac_x_A),
 .mac_x_B(mac_x_B),
 .mac_x_C(mac_x_C),
 .mac_x_P(mac_x_P),
 .mac_y_A(mac_y_A),
 .mac_y_B(mac_y_B),
 .mac_y_C(mac_y_C),
 .mac_y_P(mac_y_P),
 .S_AXI_HP0_0_araddr(araddr),
 .S_AXI_HP0_0_arvalid(arvalid),
 .S_AXI_HP0_0_arready(arready),
 .S_AXI_HP0_0_rdata(rdata),
 .S_AXI_HP0_0_rvalid(rvalid),
 .S_AXI_HP0_0_rlast(rlast),
 .S_AXI_HP0_0_rresp(rresp),
 .S_AXI_HP0_0_rready(rready),
 .S_AXI_HP0_0_arlen(4'd15),.S_AXI_HP0_0_arsize(3'd3),.S_AXI_HP0_0_arburst(2'b01),
 .S_AXI_HP0_0_arlock(2'd0),.S_AXI_HP0_0_arcache(4'd3),.S_AXI_HP0_0_arid(6'd0),
 .S_AXI_HP0_0_arprot(3'd0),.S_AXI_HP0_0_arqos(4'd0),
 .S_AXI_HP0_0_awaddr(32'd0),.S_AXI_HP0_0_awburst(2'd0),.S_AXI_HP0_0_awcache(4'd0),
 .S_AXI_HP0_0_awid(6'd0),.S_AXI_HP0_0_awlen(4'd0),.S_AXI_HP0_0_awlock(2'd0),
 .S_AXI_HP0_0_awprot(3'd0),.S_AXI_HP0_0_awqos(4'd0),.S_AXI_HP0_0_awsize(3'd0),
 .S_AXI_HP0_0_awvalid(1'b0),.S_AXI_HP0_0_wvalid(1'b0),.S_AXI_HP0_0_wdata(64'd0),
 .S_AXI_HP0_0_wid(6'd0),.S_AXI_HP0_0_wlast(1'b0),.S_AXI_HP0_0_wstrb(8'd0),.S_AXI_HP0_0_bready(1'b1),
 .S_AXI_HP1_0_araddr(h_araddr),
 .S_AXI_HP1_0_arvalid(h_arvalid),
 .S_AXI_HP1_0_arready(h_arready),
 .S_AXI_HP1_0_rdata(h_rdata),
 .S_AXI_HP1_0_rvalid(h_rvalid),
 .S_AXI_HP1_0_rlast(h_rlast),
 .S_AXI_HP1_0_rresp(h_rresp),
 .S_AXI_HP1_0_rready(1'b1),
 .S_AXI_HP1_0_arlen(4'd15),.S_AXI_HP1_0_arsize(3'd3),.S_AXI_HP1_0_arburst(2'b01),
 .S_AXI_HP1_0_arlock(2'd0),.S_AXI_HP1_0_arcache(4'd3),.S_AXI_HP1_0_arid(6'd0),
 .S_AXI_HP1_0_arprot(3'd0),.S_AXI_HP1_0_arqos(4'd0),
 .S_AXI_HP1_0_awaddr(h_awaddr),.S_AXI_HP1_0_awburst(2'd1),.S_AXI_HP1_0_awcache(4'd0),
 .S_AXI_HP1_0_awid(6'd0),.S_AXI_HP1_0_awlen(4'd15),.S_AXI_HP1_0_awlock(2'd0),
 .S_AXI_HP1_0_awprot(3'd0),.S_AXI_HP1_0_awqos(4'd0),.S_AXI_HP1_0_awsize(3'd3),
 .S_AXI_HP1_0_awvalid(h_awvalid),.S_AXI_HP1_0_wvalid(h_wvalid),.S_AXI_HP1_0_wdata(h_wdata),
 .S_AXI_HP1_0_wid(6'd0),.S_AXI_HP1_0_wlast(h_wlast),.S_AXI_HP1_0_wstrb(8'hff),.S_AXI_HP1_0_bready(1'b1),
 .S_AXI_HP1_0_awready(h_awready),
 .S_AXI_HP1_0_wready(h_wready),
 .S_AXI_HP1_0_bvalid(h_bvalid),
 .S_AXI_HP1_0_bresp(h_bresp),
 .FIXED_IO_0_mio(FIXED_IO_mio),
 .FIXED_IO_0_ps_clk(FIXED_IO_ps_clk),.FIXED_IO_0_ps_porb(FIXED_IO_ps_porb),
 .FIXED_IO_0_ps_srstb(FIXED_IO_ps_srstb),
 .FIXED_IO_0_ddr_vrn(FIXED_IO_ddr_vrn),.FIXED_IO_0_ddr_vrp(FIXED_IO_ddr_vrp),
 .DDR_addr(DDR_addr),.DDR_ba(DDR_ba),.DDR_cas_n(DDR_cas_n),
 .DDR_ck_n(DDR_ck_n),.DDR_ck_p(DDR_ck_p),.DDR_cke(DDR_cke),.DDR_cs_n(DDR_cs_n),
 .DDR_dm(DDR_dm),.DDR_dq(DDR_dq),.DDR_dqs_n(DDR_dqs_n),.DDR_dqs_p(DDR_dqs_p),
 .DDR_odt(DDR_odt),.DDR_ras_n(DDR_ras_n),.DDR_reset_n(DDR_reset_n),.DDR_we_n(DDR_we_n),

 .sample_ce(sample_ce),.pcm_in(pcm),.ps_keys(ps_word),.sys_clk(sys_clk),.pclk(pclk),.reset_n(reset_n),
 .hs(hs),.vs(vs),.de(de),.rgb(rgb),
 .hs_pipe(hs_d[3]),.vs_pipe(vs_d[3]),.de_pipe(de_d[3]),
 .TMDS_clk_p(TMDS_clk_p),.TMDS_clk_n(TMDS_clk_n),
 .TMDS_data_p(TMDS_data_p),.TMDS_data_n(TMDS_data_n),.hdmi_oen(hdmi_oen));

 // VTC supplies sync and enable. Reconstruct active pixel coordinates.
 reg [9:0] x=0,y=0;
 reg prev_de=0;
 always @(posedge pclk) begin
   prev_de<=de;
   if(!reset_n || !vs) begin x<=0; y<=0; end
   else if(de) x<=x+1'b1;
   else begin
     x<=0;
     if(prev_de) y<=y+1'b1;
   end
 end
 // Synchronize active-low board buttons, then require 5 ms stable state.
 (* ASYNC_REG="TRUE" *) reg [3:0] key_meta=4'hf, key_sync=4'hf;
 reg [3:0] keys=0;
 reg [18:0] debounce[0:3];
 integer k;
 initial for(k=0;k<4;k=k+1) debounce[k]=0;
 always @(posedge pclk) begin
   key_meta<=key_n; key_sync<=key_meta;
   for(k=0;k<4;k=k+1) begin
     if(!reset_n) begin keys[k]<=0; debounce[k]<=0; end
     else if(keys[k]==!key_sync[k]) debounce[k]<=0;
     else if(debounce[k]==19'd125999) begin keys[k]<=!key_sync[k]; debounce[k]<=0; end
     else debounce[k]<=debounce[k]+1'b1;
   end
 end
 // KEY1 up, KEY2 down, KEY3 left, KEY4 right.
 wire board_start=keys[2] && keys[3];
 wire [5:0] uart_keys;
 wire start=board_start || uart_keys[4];

 wire [9:0] gx=x,gy=y;
 wire [11:0] game_rgb;
 ps_keyboard #(.TIMEOUT_CYCLES(7560000)) keyboard(.clk(game_clk),.reset_n(reset_n),
 .ps_word(ps_word[6:0]),.keys(uart_keys));
 wire [31:0] t_araddr;
 wire t_arvalid,t_arready,t_rvalid,t_rready;
 junko_sound mixer(pclk,reset_n,textures_ready,sample_ce,paused,sound_events,pcm,
   t_araddr,t_arvalid,t_arready,t_rvalid,t_rready,
   araddr,arvalid,arready,rdata,rvalid,rlast,rresp,rready);
 wire [19:0] hp_pixel;
 wire [15:0] copy_addr;
 wire [11:0] bullet_copy;
 wire [7:0] laser_copy;
 wire video_capture;
 (* mark_debug="true" *) wire video_fault;
 hp_video video(pclk,reset_n,textures_ready,video_capture,de,gx,gy,copy_addr,{laser_copy,bullet_copy},hp_pixel,
  h_awaddr,h_awvalid,h_awready,h_wdata,h_wvalid,h_wlast,h_wready,h_bvalid,h_bresp,
  h_araddr,h_arvalid,h_arready,h_rdata,h_rvalid,h_rlast,h_rresp,video_fault);
 rv_rules schedule(.clk(pclk),.rst_n(reset_n),.snapshot(rv_snapshot),.consume(rv_consume),.video_fault(video_fault),
 .ha(rv_addr),.hw(rv_wr),.he(rv_en),.hwe(rv_we),.hr(rv_rd),.count(rv_count),.ready(rv_ready));
 touhou_core #(.DDR_VIDEO(1)) game(.rv_ready(rv_ready),.rv_count(rv_count),.rv_snapshot(rv_snapshot),.rv_consume(rv_consume),.hp_pixel(hp_pixel),.copy_addr(copy_addr),.bullet_copy(bullet_copy),.laser_copy(laser_copy),.video_capture(video_capture),.paused(paused),.sound_events(sound_events),.textures_ready(textures_ready),
 .rot_start(rot_start),
 .rot_angle(rot_angle),
 .rot_done(rot_done),
 .rot_result(rot_result),
 .mac_x_A(mac_x_A),
 .mac_x_B(mac_x_B),
 .mac_x_C(mac_x_C),
 .mac_x_P(mac_x_P),
 .mac_y_A(mac_y_A),
 .mac_y_B(mac_y_B),
 .mac_y_C(mac_y_C),
 .mac_y_P(mac_y_P),
 .araddr(t_araddr),
 .arvalid(t_arvalid),
 .arready(t_arready),
 .rdata(rdata),
 .rvalid(t_rvalid),
 .rlast(rlast),
 .rresp(rresp),
 .rready(t_rready),
 .pixel_clk(game_clk),.reset_n(reset_n),
   .scan_x(gx),.scan_y(gy),.scan_en(de),.scan_vs(vs),
   .i_btn_up(keys[0] || uart_keys[0]),.i_btn_down(keys[1] || uart_keys[1]),
   .i_btn_left((keys[2] && !board_start) || uart_keys[2]),.i_btn_right((keys[3] && !board_start) || uart_keys[3]),
   .i_btn_start(start),.i_btn_slow(uart_keys[5]),.vga_data_pin(game_rgb));
 // The game core and video pipeline share the pixel clock and four stages.

 always @(posedge pclk) begin
   hs_d<={hs_d[2:0],hs}; vs_d<={vs_d[2:0],vs};
   de_d<={de_d[2:0],de && reset_n};
 end
 assign rgb=de_d[3] ? {game_rgb[11:8],game_rgb[11:8],game_rgb[7:4],game_rgb[7:4],game_rgb[3:0],game_rgb[3:0]} : 24'b0;
endmodule
