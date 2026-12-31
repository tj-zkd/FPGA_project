`timescale 1ns/1ps
module pair_tb;
 reg clk=0,rst_n=0,frame=0,clear=0,tw=0;
 reg [1:0] alive=3;
 reg [12:0] ta=0;
 reg [31:0] lut[0:5424];
 reg [9:0] px=200,py=310;
 wire [10:0] snap;wire [7:0] count;wire ready,consume;
 integer i,j,clocks,shots=0,stamps=0,writes=0,frames=0,peak=0;
 always #5 clk=~clk;
 rv_rules rv(clk,rst_n,snap,consume,1'b0,16'd0,32'd0,1'b0,4'd0,,count,ready);
`define COMMON .i_clk_25M(clk),.i_rst_n(rst_n),.i_clear(clear),.i_frame_pulse(frame),.i_cur_x(10'd0),.i_cur_y(10'd0),.i_player_x(px),.i_player_y(py),.i_player_fx(7'b0),.i_player_fy(7'b0),.i_player_inv(1'b0),.i_fire_en(1'b1),.fairy_alive(alive),.i_pattern_phase(3'b0),.i_boss_x(10'd224),.i_boss_y(10'd110),.i_vx_raw(16'd0),.i_vy_raw(16'd0),.i_card2_scatter_valid(6'b0),.i_card2_scatter_x(120'b0),.i_card2_scatter_y(120'b0),.i_card2_scatter_side(6'b0),.trig_wr(tw),.trig_addr(ta),.trig_value(lut[ta])
 gpu_bullet_manager #(.N_BULLETS(512)) dut(.rv_ready(ready),.rv_count(count),.rv_snapshot(snap),.rv_consume(consume),`COMMON);
 old_manager #(.N_BULLETS(512)) refm(`COMMON);
 // Compare ordered transactions, including IDs and state. The previous
 // engine enters its normalization wait even when the shooter is dead.
 reg [155:0] fifo[0:1023];
 reg [20:0] pix[0:1023];
 integer wi=0,ri=0,wp=0,rp=0,lead=0,early=0,hits=0,rhits=0;
 always @(negedge clk) if(rst_n && !clear) begin
   if(dut.shot_written!==refm.shot_written)$fatal(1,"shot mismatch");
   if(dut.shot_written)shots=shots+1;
   if(dut.o_hit_event)hits=hits+1;
   if(refm.o_hit_event)rhits=rhits+1;
   if(dut.store_pending)begin
      fifo[wi%1024]={dut.store_addr_q,dut.store_data_q};
      if((^fifo[wi%1024])===1'bx)$fatal(1,"unknown state");
      wi=wi+1;
   end
   if(refm.store_pending)begin
      if(ri>=wi || fifo[ri%1024]!=={refm.store_addr_q,refm.store_data_q})$fatal(1,"state frame=%d",frames);
      ri=ri+1;writes=writes+1;
   end
   if(dut.o_stamp_valid)begin
      pix[wp%1024]={dut.o_stamp_x,dut.o_stamp_y,dut.o_stamp_shade};
      if((^pix[wp%1024])===1'bx)$fatal(1,"unknown pixel");
      wp=wp+1;
   end
   if(refm.o_stamp_valid)begin
      if(rp>=wp || pix[rp%1024]!=={refm.o_stamp_x,refm.o_stamp_y,refm.o_stamp_shade})$fatal(1,"pixel mismatch frame=%d",frames);
      rp=rp+1;stamps=stamps+1;
   end
   if(wi-ri>=1024 || wp-rp>=1024)$fatal(1,"queue overflow");
 end
 initial begin
   $readmemh("tests/expected_trig.mem",lut);
   repeat(12)@(negedge clk);
   rst_n=1;tw=1;
   for(i=5120;i<5425;i=i+1)begin ta=i;@(negedge clk);end
   tw=0;
   for(j=0;j<120;j=j+1)begin
     if(j==60)alive=2;
     px=110+j;
     repeat(160)@(negedge clk);
     if(ready!==1 || dut.w_spawn_count!==refm.w_spawn_count)$fatal(1,"dispatch %d",j);
     frame=1;@(negedge clk);frame=0;clocks=0;
     while(!dut.o_render_idle && clocks<420000)begin @(negedge clk);clocks=clocks+1;end
     lead=0;
     while(!refm.o_render_idle && lead<128)begin @(negedge clk);lead=lead+1;end
     if(lead>0)begin
       $display("frame=%d earlier idle by %d cycles",j,lead);early=early+1;
       if(j!=53 && j!=59 && j!=83 && j!=89)$fatal(1,"unexpected lead");
     end
     repeat(3)@(negedge clk);
     if(ri!=wi || rp!=wp || hits!=rhits || dut.b_act!==refm.b_act)$fatal(1,"frame end divergence");
     if(!refm.o_render_idle || clocks>=420000)$fatal(1,"timeout");
     if(clocks>peak)peak=clocks;
     frames=frames+1;
   end
   if(shots!=80 || stamps==0 || rv.misses!=0)$fatal(1,"invalid test shots=%d",shots);
   $display("PASS frames=%d shots=%d writes=%d stamps=%d peak=%d misses=%d",frames,shots,writes,stamps,peak,rv.misses);
   $finish;
 end
endmodule
