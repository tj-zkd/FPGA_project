`timescale 1ns/1ps
module card2_steering_tb;
reg clk=0,rst=0,en=0,frame=0,start=0;always #5 clk=~clk;
wire [9:0] x,y;wire moving,right;wire [15:0] rng;
boss2_spell_motion d(.clk(clk),.reset_n(rst),.enable(en),.frame_pulse(frame),.start_move(start),.seed(16'h1234),.initial_x(10'd196),.initial_y(10'd107),.player_x(10'd224),.x(x),.y(y),.moving(moving),.direction_right(right),.rng_state(rng));
task tick;begin @(negedge clk);frame=1;@(negedge clk);frame=0;repeat(40)@(negedge clk);end endtask
integer i;reg signed [23:0] previous,delta,last_delta;
initial begin
 repeat(3)@(negedge clk);rst=1;en=1;tick;
 force d.candidate=0;repeat(4)@(negedge clk);start=1;tick;start=0;
 if(!moving || d.remaining!=30)$fatal(1,"motion start");
 previous=d.pos_x;last_delta=999999;
 for(i=0;i<30;i=i+1)begin
  tick;delta=d.pos_x-previous;
  if(delta<0 || delta>last_delta)$fatal(1,"wrong decay frame %0d delta %0d previous %0d",i,delta,last_delta);
  last_delta=delta;previous=d.pos_x;
 end
 if(moving || d.remaining!=0 || x<224 || x>225 || y!=107)$fatal(1,"final position %d %d",x,y);
 $display("PASS 30-frame steering, angle, monotonic deceleration, position");$finish;
end
endmodule
