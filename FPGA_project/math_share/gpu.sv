`timescale 1ns/1ps
module gpu_test;
 reg [2:0] phase=0;
 reg [5:0] mask=0;
 integer phaseid,limit,contacts=0;
 reg clk=0,rst_n=0,frame=0,clear=0,tw=0;
 reg [1:0] alive=3;
 reg [12:0] ta=0;
 reg [31:0] lut[0:5424];
 reg [9:0] px=200,py=310;
 wire [10:0] snap;wire [7:0] count;wire ready,consume;
 integer i,j,clocks,shots=0,stamps=0,writes=0,frames=0,peak=0;
 always #5 clk=~clk;
 rv_rules rv(clk,rst_n,snap,consume,1'b0,16'd0,32'd0,1'b0,4'd0,,count,ready);
`define COMMON .i_clk_25M(clk),.i_rst_n(rst_n),.i_clear(clear),.i_frame_pulse(frame),.i_cur_x(10'd0),.i_cur_y(10'd0),.i_player_x(px),.i_player_y(py),.i_player_fx(7'b0),.i_player_fy(7'b0),.i_player_inv(1'b0),.i_fire_en(1'b1),.fairy_alive(alive),.i_pattern_phase(phase),.i_boss_x(10'd224),.i_boss_y(10'd110),.i_vx_raw(16'd0),.i_vy_raw(16'd0),.i_card2_scatter_valid(mask),.i_card2_scatter_x({6{20'd14336}}),.i_card2_scatter_y({6{20'd10240}}),.i_card2_scatter_side(12'h4e4),.trig_wr(tw),.trig_addr(ta),.trig_value(lut[ta])
 gpu_bullet_manager #(.N_BULLETS(512)) dut(.rv_ready(ready),.rv_count(count),.rv_snapshot(snap),.rv_consume(consume),`COMMON);
 gpu_ref #(.N_BULLETS(512)) refm(.rv_ready(ready),.rv_count(count),`COMMON);
 always @(negedge clk)if(rst_n && !clear)begin
  if({dut.state,dut.b_act,dut.shot_written,dut.store_pending,dut.o_hit_event,dut.o_stamp_valid} !==
     {refm.state,refm.b_act,refm.shot_written,refm.store_pending,refm.o_hit_event,refm.o_stamp_valid})
      $fatal(1,"control phase=%d frame=%d",phase,frames);
  if(dut.shot_written)shots=shots+1;
  if(dut.o_hit_event)contacts=contacts+1;
  if(dut.store_pending)begin
    writes=writes+1;
    if({dut.store_addr_q,dut.store_data_q}!=={refm.store_addr_q,refm.store_data_q} || (^dut.store_data_q)===1'bx)
      $fatal(1,"state phase=%d frame=%d slot=%d new=%h old=%h",phase,frames,dut.store_addr_q,dut.store_data_q,refm.store_data_q);
  end
  if(dut.o_stamp_valid)begin
    stamps=stamps+1;
    if({dut.o_stamp_x,dut.o_stamp_y,dut.o_stamp_shade}!=={refm.o_stamp_x,refm.o_stamp_y,refm.o_stamp_shade})
     $fatal(1,"stamp");
  end
 end
 initial begin
   $readmemh("tests/expected_trig.mem",lut);
   repeat(12)@(negedge clk);rst_n=1;tw=1;
   for(i=5120;i<5425;i=i+1)begin ta=i;@(negedge clk);end
   tw=0;
   for(phaseid=0;phaseid<=6;phaseid=phaseid+1)begin
     phase=phaseid;clear=1;repeat(4)@(negedge clk);clear=0;
     case(phaseid)
       0:limit=120;
       1:limit=72;
       2:limit=45;
       3:limit=90;
       4:limit=54;
       5:limit=28;
       default:limit=35;
     endcase
     if(phaseid==1)begin dut.pattern_timer=60;refm.pattern_timer=60;end
     if(phaseid==3)begin dut.pattern_timer=179;refm.pattern_timer=179;end
     if(phaseid==5)begin dut.boss3_delay=0;refm.boss3_delay=0;end
     for(j=0;j<limit;j=j+1)begin
       mask=phase==4 && j%6==0 ? 63 : 0;
       alive=j<60 ? 3 : 2;px=100+(j*7)%250;py=80+(j*3)%300;
       repeat(160)@(negedge clk);
       frame=1;@(negedge clk);frame=0;clocks=0;
       while(!dut.o_render_idle && clocks<420000)begin @(negedge clk);clocks=clocks+1;end
       repeat(3)@(negedge clk);
       if(!refm.o_render_idle || clocks>=420000)$fatal(1,"timeout");
       frames=frames+1;
     end
     $display("phase=%d cumulative shots=%d writes=%d pixels=%d",phase,shots,writes,stamps);
   end
   if(shots<300 || contacts==0 || stamps==0)$fatal(1,"coverage");
   $display("PASS frames=%d shots=%d writes=%d stamps=%d hit_cycles=%d",frames,shots,writes,stamps,contacts);
   $finish;
 end
endmodule

