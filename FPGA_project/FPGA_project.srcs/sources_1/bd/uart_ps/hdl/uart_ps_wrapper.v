//Copyright 1986-2019 Xilinx, Inc. All Rights Reserved.
//--------------------------------------------------------------------------------
//Tool Version: Vivado v.2019.1 (win64) Build 2552052 Fri May 24 14:49:42 MDT 2019
//Date        : Thu Dec 31 23:14:00 2026
//Host        : LAPTOP-V5CU08Q1 running 64-bit major release  (build 9200)
//Command     : generate_target uart_ps_wrapper.bd
//Design      : uart_ps_wrapper
//Purpose     : IP block netlist
//--------------------------------------------------------------------------------
`timescale 1 ps / 1 ps

module uart_ps_wrapper
   (DDR_addr,
    DDR_ba,
    DDR_cas_n,
    DDR_ck_n,
    DDR_ck_p,
    DDR_cke,
    DDR_cs_n,
    DDR_dm,
    DDR_dq,
    DDR_dqs_n,
    DDR_dqs_p,
    DDR_odt,
    DDR_ras_n,
    DDR_reset_n,
    DDR_we_n,
    FIXED_IO_0_ddr_vrn,
    FIXED_IO_0_ddr_vrp,
    FIXED_IO_0_mio,
    FIXED_IO_0_ps_clk,
    FIXED_IO_0_ps_porb,
    FIXED_IO_0_ps_srstb,
    S_AXI_HP0_0_araddr,
    S_AXI_HP0_0_arburst,
    S_AXI_HP0_0_arcache,
    S_AXI_HP0_0_arid,
    S_AXI_HP0_0_arlen,
    S_AXI_HP0_0_arlock,
    S_AXI_HP0_0_arprot,
    S_AXI_HP0_0_arqos,
    S_AXI_HP0_0_arready,
    S_AXI_HP0_0_arsize,
    S_AXI_HP0_0_arvalid,
    S_AXI_HP0_0_awaddr,
    S_AXI_HP0_0_awburst,
    S_AXI_HP0_0_awcache,
    S_AXI_HP0_0_awid,
    S_AXI_HP0_0_awlen,
    S_AXI_HP0_0_awlock,
    S_AXI_HP0_0_awprot,
    S_AXI_HP0_0_awqos,
    S_AXI_HP0_0_awready,
    S_AXI_HP0_0_awsize,
    S_AXI_HP0_0_awvalid,
    S_AXI_HP0_0_bid,
    S_AXI_HP0_0_bready,
    S_AXI_HP0_0_bresp,
    S_AXI_HP0_0_bvalid,
    S_AXI_HP0_0_rdata,
    S_AXI_HP0_0_rid,
    S_AXI_HP0_0_rlast,
    S_AXI_HP0_0_rready,
    S_AXI_HP0_0_rresp,
    S_AXI_HP0_0_rvalid,
    S_AXI_HP0_0_wdata,
    S_AXI_HP0_0_wid,
    S_AXI_HP0_0_wlast,
    S_AXI_HP0_0_wready,
    S_AXI_HP0_0_wstrb,
    S_AXI_HP0_0_wvalid,
    S_AXI_HP1_0_araddr,
    S_AXI_HP1_0_arburst,
    S_AXI_HP1_0_arcache,
    S_AXI_HP1_0_arid,
    S_AXI_HP1_0_arlen,
    S_AXI_HP1_0_arlock,
    S_AXI_HP1_0_arprot,
    S_AXI_HP1_0_arqos,
    S_AXI_HP1_0_arready,
    S_AXI_HP1_0_arsize,
    S_AXI_HP1_0_arvalid,
    S_AXI_HP1_0_awaddr,
    S_AXI_HP1_0_awburst,
    S_AXI_HP1_0_awcache,
    S_AXI_HP1_0_awid,
    S_AXI_HP1_0_awlen,
    S_AXI_HP1_0_awlock,
    S_AXI_HP1_0_awprot,
    S_AXI_HP1_0_awqos,
    S_AXI_HP1_0_awready,
    S_AXI_HP1_0_awsize,
    S_AXI_HP1_0_awvalid,
    S_AXI_HP1_0_bid,
    S_AXI_HP1_0_bready,
    S_AXI_HP1_0_bresp,
    S_AXI_HP1_0_bvalid,
    S_AXI_HP1_0_rdata,
    S_AXI_HP1_0_rid,
    S_AXI_HP1_0_rlast,
    S_AXI_HP1_0_rready,
    S_AXI_HP1_0_rresp,
    S_AXI_HP1_0_rvalid,
    S_AXI_HP1_0_wdata,
    S_AXI_HP1_0_wid,
    S_AXI_HP1_0_wlast,
    S_AXI_HP1_0_wready,
    S_AXI_HP1_0_wstrb,
    S_AXI_HP1_0_wvalid,
    TMDS_clk_n,
    TMDS_clk_p,
    TMDS_data_n,
    TMDS_data_p,
    de,
    de_pipe,
    hdmi_oen,
    hs,
    hs_pipe,
    loader_addr,
    loader_clk,
    loader_din,
    loader_dout,
    loader_en,
    loader_rst,
    loader_we,
    mac_x_A,
    mac_x_B,
    mac_x_C,
    mac_x_P,
    mac_y_A,
    mac_y_B,
    mac_y_C,
    mac_y_P,
    pclk,
    pcm_in,
    ps_keys,
    reset_n,
    rgb,
    rot_angle,
    rot_done,
    rot_result,
    rot_start,
    sample_ce,
    sys_clk,
    vs,
    vs_pipe);
  inout [14:0]DDR_addr;
  inout [2:0]DDR_ba;
  inout DDR_cas_n;
  inout DDR_ck_n;
  inout DDR_ck_p;
  inout DDR_cke;
  inout DDR_cs_n;
  inout [3:0]DDR_dm;
  inout [31:0]DDR_dq;
  inout [3:0]DDR_dqs_n;
  inout [3:0]DDR_dqs_p;
  inout DDR_odt;
  inout DDR_ras_n;
  inout DDR_reset_n;
  inout DDR_we_n;
  inout FIXED_IO_0_ddr_vrn;
  inout FIXED_IO_0_ddr_vrp;
  inout [53:0]FIXED_IO_0_mio;
  inout FIXED_IO_0_ps_clk;
  inout FIXED_IO_0_ps_porb;
  inout FIXED_IO_0_ps_srstb;
  input [31:0]S_AXI_HP0_0_araddr;
  input [1:0]S_AXI_HP0_0_arburst;
  input [3:0]S_AXI_HP0_0_arcache;
  input [5:0]S_AXI_HP0_0_arid;
  input [3:0]S_AXI_HP0_0_arlen;
  input [1:0]S_AXI_HP0_0_arlock;
  input [2:0]S_AXI_HP0_0_arprot;
  input [3:0]S_AXI_HP0_0_arqos;
  output S_AXI_HP0_0_arready;
  input [2:0]S_AXI_HP0_0_arsize;
  input S_AXI_HP0_0_arvalid;
  input [31:0]S_AXI_HP0_0_awaddr;
  input [1:0]S_AXI_HP0_0_awburst;
  input [3:0]S_AXI_HP0_0_awcache;
  input [5:0]S_AXI_HP0_0_awid;
  input [3:0]S_AXI_HP0_0_awlen;
  input [1:0]S_AXI_HP0_0_awlock;
  input [2:0]S_AXI_HP0_0_awprot;
  input [3:0]S_AXI_HP0_0_awqos;
  output S_AXI_HP0_0_awready;
  input [2:0]S_AXI_HP0_0_awsize;
  input S_AXI_HP0_0_awvalid;
  output [5:0]S_AXI_HP0_0_bid;
  input S_AXI_HP0_0_bready;
  output [1:0]S_AXI_HP0_0_bresp;
  output S_AXI_HP0_0_bvalid;
  output [63:0]S_AXI_HP0_0_rdata;
  output [5:0]S_AXI_HP0_0_rid;
  output S_AXI_HP0_0_rlast;
  input S_AXI_HP0_0_rready;
  output [1:0]S_AXI_HP0_0_rresp;
  output S_AXI_HP0_0_rvalid;
  input [63:0]S_AXI_HP0_0_wdata;
  input [5:0]S_AXI_HP0_0_wid;
  input S_AXI_HP0_0_wlast;
  output S_AXI_HP0_0_wready;
  input [7:0]S_AXI_HP0_0_wstrb;
  input S_AXI_HP0_0_wvalid;
  input [31:0]S_AXI_HP1_0_araddr;
  input [1:0]S_AXI_HP1_0_arburst;
  input [3:0]S_AXI_HP1_0_arcache;
  input [5:0]S_AXI_HP1_0_arid;
  input [3:0]S_AXI_HP1_0_arlen;
  input [1:0]S_AXI_HP1_0_arlock;
  input [2:0]S_AXI_HP1_0_arprot;
  input [3:0]S_AXI_HP1_0_arqos;
  output S_AXI_HP1_0_arready;
  input [2:0]S_AXI_HP1_0_arsize;
  input S_AXI_HP1_0_arvalid;
  input [31:0]S_AXI_HP1_0_awaddr;
  input [1:0]S_AXI_HP1_0_awburst;
  input [3:0]S_AXI_HP1_0_awcache;
  input [5:0]S_AXI_HP1_0_awid;
  input [3:0]S_AXI_HP1_0_awlen;
  input [1:0]S_AXI_HP1_0_awlock;
  input [2:0]S_AXI_HP1_0_awprot;
  input [3:0]S_AXI_HP1_0_awqos;
  output S_AXI_HP1_0_awready;
  input [2:0]S_AXI_HP1_0_awsize;
  input S_AXI_HP1_0_awvalid;
  output [5:0]S_AXI_HP1_0_bid;
  input S_AXI_HP1_0_bready;
  output [1:0]S_AXI_HP1_0_bresp;
  output S_AXI_HP1_0_bvalid;
  output [63:0]S_AXI_HP1_0_rdata;
  output [5:0]S_AXI_HP1_0_rid;
  output S_AXI_HP1_0_rlast;
  input S_AXI_HP1_0_rready;
  output [1:0]S_AXI_HP1_0_rresp;
  output S_AXI_HP1_0_rvalid;
  input [63:0]S_AXI_HP1_0_wdata;
  input [5:0]S_AXI_HP1_0_wid;
  input S_AXI_HP1_0_wlast;
  output S_AXI_HP1_0_wready;
  input [7:0]S_AXI_HP1_0_wstrb;
  input S_AXI_HP1_0_wvalid;
  output TMDS_clk_n;
  output TMDS_clk_p;
  output [2:0]TMDS_data_n;
  output [2:0]TMDS_data_p;
  output de;
  input de_pipe;
  output hdmi_oen;
  output hs;
  input hs_pipe;
  output [15:0]loader_addr;
  output loader_clk;
  output [31:0]loader_din;
  input [31:0]loader_dout;
  output loader_en;
  output loader_rst;
  output [3:0]loader_we;
  input [17:0]mac_x_A;
  input [17:0]mac_x_B;
  input [47:0]mac_x_C;
  output [47:0]mac_x_P;
  input [17:0]mac_y_A;
  input [17:0]mac_y_B;
  input [47:0]mac_y_C;
  output [47:0]mac_y_P;
  output pclk;
  input [31:0]pcm_in;
  output [7:0]ps_keys;
  output [0:0]reset_n;
  input [23:0]rgb;
  input [15:0]rot_angle;
  output rot_done;
  output [31:0]rot_result;
  input rot_start;
  output sample_ce;
  input sys_clk;
  output vs;
  input vs_pipe;

  wire [14:0]DDR_addr;
  wire [2:0]DDR_ba;
  wire DDR_cas_n;
  wire DDR_ck_n;
  wire DDR_ck_p;
  wire DDR_cke;
  wire DDR_cs_n;
  wire [3:0]DDR_dm;
  wire [31:0]DDR_dq;
  wire [3:0]DDR_dqs_n;
  wire [3:0]DDR_dqs_p;
  wire DDR_odt;
  wire DDR_ras_n;
  wire DDR_reset_n;
  wire DDR_we_n;
  wire FIXED_IO_0_ddr_vrn;
  wire FIXED_IO_0_ddr_vrp;
  wire [53:0]FIXED_IO_0_mio;
  wire FIXED_IO_0_ps_clk;
  wire FIXED_IO_0_ps_porb;
  wire FIXED_IO_0_ps_srstb;
  wire [31:0]S_AXI_HP0_0_araddr;
  wire [1:0]S_AXI_HP0_0_arburst;
  wire [3:0]S_AXI_HP0_0_arcache;
  wire [5:0]S_AXI_HP0_0_arid;
  wire [3:0]S_AXI_HP0_0_arlen;
  wire [1:0]S_AXI_HP0_0_arlock;
  wire [2:0]S_AXI_HP0_0_arprot;
  wire [3:0]S_AXI_HP0_0_arqos;
  wire S_AXI_HP0_0_arready;
  wire [2:0]S_AXI_HP0_0_arsize;
  wire S_AXI_HP0_0_arvalid;
  wire [31:0]S_AXI_HP0_0_awaddr;
  wire [1:0]S_AXI_HP0_0_awburst;
  wire [3:0]S_AXI_HP0_0_awcache;
  wire [5:0]S_AXI_HP0_0_awid;
  wire [3:0]S_AXI_HP0_0_awlen;
  wire [1:0]S_AXI_HP0_0_awlock;
  wire [2:0]S_AXI_HP0_0_awprot;
  wire [3:0]S_AXI_HP0_0_awqos;
  wire S_AXI_HP0_0_awready;
  wire [2:0]S_AXI_HP0_0_awsize;
  wire S_AXI_HP0_0_awvalid;
  wire [5:0]S_AXI_HP0_0_bid;
  wire S_AXI_HP0_0_bready;
  wire [1:0]S_AXI_HP0_0_bresp;
  wire S_AXI_HP0_0_bvalid;
  wire [63:0]S_AXI_HP0_0_rdata;
  wire [5:0]S_AXI_HP0_0_rid;
  wire S_AXI_HP0_0_rlast;
  wire S_AXI_HP0_0_rready;
  wire [1:0]S_AXI_HP0_0_rresp;
  wire S_AXI_HP0_0_rvalid;
  wire [63:0]S_AXI_HP0_0_wdata;
  wire [5:0]S_AXI_HP0_0_wid;
  wire S_AXI_HP0_0_wlast;
  wire S_AXI_HP0_0_wready;
  wire [7:0]S_AXI_HP0_0_wstrb;
  wire S_AXI_HP0_0_wvalid;
  wire [31:0]S_AXI_HP1_0_araddr;
  wire [1:0]S_AXI_HP1_0_arburst;
  wire [3:0]S_AXI_HP1_0_arcache;
  wire [5:0]S_AXI_HP1_0_arid;
  wire [3:0]S_AXI_HP1_0_arlen;
  wire [1:0]S_AXI_HP1_0_arlock;
  wire [2:0]S_AXI_HP1_0_arprot;
  wire [3:0]S_AXI_HP1_0_arqos;
  wire S_AXI_HP1_0_arready;
  wire [2:0]S_AXI_HP1_0_arsize;
  wire S_AXI_HP1_0_arvalid;
  wire [31:0]S_AXI_HP1_0_awaddr;
  wire [1:0]S_AXI_HP1_0_awburst;
  wire [3:0]S_AXI_HP1_0_awcache;
  wire [5:0]S_AXI_HP1_0_awid;
  wire [3:0]S_AXI_HP1_0_awlen;
  wire [1:0]S_AXI_HP1_0_awlock;
  wire [2:0]S_AXI_HP1_0_awprot;
  wire [3:0]S_AXI_HP1_0_awqos;
  wire S_AXI_HP1_0_awready;
  wire [2:0]S_AXI_HP1_0_awsize;
  wire S_AXI_HP1_0_awvalid;
  wire [5:0]S_AXI_HP1_0_bid;
  wire S_AXI_HP1_0_bready;
  wire [1:0]S_AXI_HP1_0_bresp;
  wire S_AXI_HP1_0_bvalid;
  wire [63:0]S_AXI_HP1_0_rdata;
  wire [5:0]S_AXI_HP1_0_rid;
  wire S_AXI_HP1_0_rlast;
  wire S_AXI_HP1_0_rready;
  wire [1:0]S_AXI_HP1_0_rresp;
  wire S_AXI_HP1_0_rvalid;
  wire [63:0]S_AXI_HP1_0_wdata;
  wire [5:0]S_AXI_HP1_0_wid;
  wire S_AXI_HP1_0_wlast;
  wire S_AXI_HP1_0_wready;
  wire [7:0]S_AXI_HP1_0_wstrb;
  wire S_AXI_HP1_0_wvalid;
  wire TMDS_clk_n;
  wire TMDS_clk_p;
  wire [2:0]TMDS_data_n;
  wire [2:0]TMDS_data_p;
  wire de;
  wire de_pipe;
  wire hdmi_oen;
  wire hs;
  wire hs_pipe;
  wire [15:0]loader_addr;
  wire loader_clk;
  wire [31:0]loader_din;
  wire [31:0]loader_dout;
  wire loader_en;
  wire loader_rst;
  wire [3:0]loader_we;
  wire [17:0]mac_x_A;
  wire [17:0]mac_x_B;
  wire [47:0]mac_x_C;
  wire [47:0]mac_x_P;
  wire [17:0]mac_y_A;
  wire [17:0]mac_y_B;
  wire [47:0]mac_y_C;
  wire [47:0]mac_y_P;
  wire pclk;
  wire [31:0]pcm_in;
  wire [7:0]ps_keys;
  wire [0:0]reset_n;
  wire [23:0]rgb;
  wire [15:0]rot_angle;
  wire rot_done;
  wire [31:0]rot_result;
  wire rot_start;
  wire sample_ce;
  wire sys_clk;
  wire vs;
  wire vs_pipe;

  uart_ps uart_ps_i
       (.DDR_addr(DDR_addr),
        .DDR_ba(DDR_ba),
        .DDR_cas_n(DDR_cas_n),
        .DDR_ck_n(DDR_ck_n),
        .DDR_ck_p(DDR_ck_p),
        .DDR_cke(DDR_cke),
        .DDR_cs_n(DDR_cs_n),
        .DDR_dm(DDR_dm),
        .DDR_dq(DDR_dq),
        .DDR_dqs_n(DDR_dqs_n),
        .DDR_dqs_p(DDR_dqs_p),
        .DDR_odt(DDR_odt),
        .DDR_ras_n(DDR_ras_n),
        .DDR_reset_n(DDR_reset_n),
        .DDR_we_n(DDR_we_n),
        .FIXED_IO_0_ddr_vrn(FIXED_IO_0_ddr_vrn),
        .FIXED_IO_0_ddr_vrp(FIXED_IO_0_ddr_vrp),
        .FIXED_IO_0_mio(FIXED_IO_0_mio),
        .FIXED_IO_0_ps_clk(FIXED_IO_0_ps_clk),
        .FIXED_IO_0_ps_porb(FIXED_IO_0_ps_porb),
        .FIXED_IO_0_ps_srstb(FIXED_IO_0_ps_srstb),
        .S_AXI_HP0_0_araddr(S_AXI_HP0_0_araddr),
        .S_AXI_HP0_0_arburst(S_AXI_HP0_0_arburst),
        .S_AXI_HP0_0_arcache(S_AXI_HP0_0_arcache),
        .S_AXI_HP0_0_arid(S_AXI_HP0_0_arid),
        .S_AXI_HP0_0_arlen(S_AXI_HP0_0_arlen),
        .S_AXI_HP0_0_arlock(S_AXI_HP0_0_arlock),
        .S_AXI_HP0_0_arprot(S_AXI_HP0_0_arprot),
        .S_AXI_HP0_0_arqos(S_AXI_HP0_0_arqos),
        .S_AXI_HP0_0_arready(S_AXI_HP0_0_arready),
        .S_AXI_HP0_0_arsize(S_AXI_HP0_0_arsize),
        .S_AXI_HP0_0_arvalid(S_AXI_HP0_0_arvalid),
        .S_AXI_HP0_0_awaddr(S_AXI_HP0_0_awaddr),
        .S_AXI_HP0_0_awburst(S_AXI_HP0_0_awburst),
        .S_AXI_HP0_0_awcache(S_AXI_HP0_0_awcache),
        .S_AXI_HP0_0_awid(S_AXI_HP0_0_awid),
        .S_AXI_HP0_0_awlen(S_AXI_HP0_0_awlen),
        .S_AXI_HP0_0_awlock(S_AXI_HP0_0_awlock),
        .S_AXI_HP0_0_awprot(S_AXI_HP0_0_awprot),
        .S_AXI_HP0_0_awqos(S_AXI_HP0_0_awqos),
        .S_AXI_HP0_0_awready(S_AXI_HP0_0_awready),
        .S_AXI_HP0_0_awsize(S_AXI_HP0_0_awsize),
        .S_AXI_HP0_0_awvalid(S_AXI_HP0_0_awvalid),
        .S_AXI_HP0_0_bid(S_AXI_HP0_0_bid),
        .S_AXI_HP0_0_bready(S_AXI_HP0_0_bready),
        .S_AXI_HP0_0_bresp(S_AXI_HP0_0_bresp),
        .S_AXI_HP0_0_bvalid(S_AXI_HP0_0_bvalid),
        .S_AXI_HP0_0_rdata(S_AXI_HP0_0_rdata),
        .S_AXI_HP0_0_rid(S_AXI_HP0_0_rid),
        .S_AXI_HP0_0_rlast(S_AXI_HP0_0_rlast),
        .S_AXI_HP0_0_rready(S_AXI_HP0_0_rready),
        .S_AXI_HP0_0_rresp(S_AXI_HP0_0_rresp),
        .S_AXI_HP0_0_rvalid(S_AXI_HP0_0_rvalid),
        .S_AXI_HP0_0_wdata(S_AXI_HP0_0_wdata),
        .S_AXI_HP0_0_wid(S_AXI_HP0_0_wid),
        .S_AXI_HP0_0_wlast(S_AXI_HP0_0_wlast),
        .S_AXI_HP0_0_wready(S_AXI_HP0_0_wready),
        .S_AXI_HP0_0_wstrb(S_AXI_HP0_0_wstrb),
        .S_AXI_HP0_0_wvalid(S_AXI_HP0_0_wvalid),
        .S_AXI_HP1_0_araddr(S_AXI_HP1_0_araddr),
        .S_AXI_HP1_0_arburst(S_AXI_HP1_0_arburst),
        .S_AXI_HP1_0_arcache(S_AXI_HP1_0_arcache),
        .S_AXI_HP1_0_arid(S_AXI_HP1_0_arid),
        .S_AXI_HP1_0_arlen(S_AXI_HP1_0_arlen),
        .S_AXI_HP1_0_arlock(S_AXI_HP1_0_arlock),
        .S_AXI_HP1_0_arprot(S_AXI_HP1_0_arprot),
        .S_AXI_HP1_0_arqos(S_AXI_HP1_0_arqos),
        .S_AXI_HP1_0_arready(S_AXI_HP1_0_arready),
        .S_AXI_HP1_0_arsize(S_AXI_HP1_0_arsize),
        .S_AXI_HP1_0_arvalid(S_AXI_HP1_0_arvalid),
        .S_AXI_HP1_0_awaddr(S_AXI_HP1_0_awaddr),
        .S_AXI_HP1_0_awburst(S_AXI_HP1_0_awburst),
        .S_AXI_HP1_0_awcache(S_AXI_HP1_0_awcache),
        .S_AXI_HP1_0_awid(S_AXI_HP1_0_awid),
        .S_AXI_HP1_0_awlen(S_AXI_HP1_0_awlen),
        .S_AXI_HP1_0_awlock(S_AXI_HP1_0_awlock),
        .S_AXI_HP1_0_awprot(S_AXI_HP1_0_awprot),
        .S_AXI_HP1_0_awqos(S_AXI_HP1_0_awqos),
        .S_AXI_HP1_0_awready(S_AXI_HP1_0_awready),
        .S_AXI_HP1_0_awsize(S_AXI_HP1_0_awsize),
        .S_AXI_HP1_0_awvalid(S_AXI_HP1_0_awvalid),
        .S_AXI_HP1_0_bid(S_AXI_HP1_0_bid),
        .S_AXI_HP1_0_bready(S_AXI_HP1_0_bready),
        .S_AXI_HP1_0_bresp(S_AXI_HP1_0_bresp),
        .S_AXI_HP1_0_bvalid(S_AXI_HP1_0_bvalid),
        .S_AXI_HP1_0_rdata(S_AXI_HP1_0_rdata),
        .S_AXI_HP1_0_rid(S_AXI_HP1_0_rid),
        .S_AXI_HP1_0_rlast(S_AXI_HP1_0_rlast),
        .S_AXI_HP1_0_rready(S_AXI_HP1_0_rready),
        .S_AXI_HP1_0_rresp(S_AXI_HP1_0_rresp),
        .S_AXI_HP1_0_rvalid(S_AXI_HP1_0_rvalid),
        .S_AXI_HP1_0_wdata(S_AXI_HP1_0_wdata),
        .S_AXI_HP1_0_wid(S_AXI_HP1_0_wid),
        .S_AXI_HP1_0_wlast(S_AXI_HP1_0_wlast),
        .S_AXI_HP1_0_wready(S_AXI_HP1_0_wready),
        .S_AXI_HP1_0_wstrb(S_AXI_HP1_0_wstrb),
        .S_AXI_HP1_0_wvalid(S_AXI_HP1_0_wvalid),
        .TMDS_clk_n(TMDS_clk_n),
        .TMDS_clk_p(TMDS_clk_p),
        .TMDS_data_n(TMDS_data_n),
        .TMDS_data_p(TMDS_data_p),
        .de(de),
        .de_pipe(de_pipe),
        .hdmi_oen(hdmi_oen),
        .hs(hs),
        .hs_pipe(hs_pipe),
        .loader_addr(loader_addr),
        .loader_clk(loader_clk),
        .loader_din(loader_din),
        .loader_dout(loader_dout),
        .loader_en(loader_en),
        .loader_rst(loader_rst),
        .loader_we(loader_we),
        .mac_x_A(mac_x_A),
        .mac_x_B(mac_x_B),
        .mac_x_C(mac_x_C),
        .mac_x_P(mac_x_P),
        .mac_y_A(mac_y_A),
        .mac_y_B(mac_y_B),
        .mac_y_C(mac_y_C),
        .mac_y_P(mac_y_P),
        .pclk(pclk),
        .pcm_in(pcm_in),
        .ps_keys(ps_keys),
        .reset_n(reset_n),
        .rgb(rgb),
        .rot_angle(rot_angle),
        .rot_done(rot_done),
        .rot_result(rot_result),
        .rot_start(rot_start),
        .sample_ce(sample_ce),
        .sys_clk(sys_clk),
        .vs(vs),
        .vs_pipe(vs_pipe));
endmodule
