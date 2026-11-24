`timescale 1ns/1ps
module boss1_motion_tb;
reg clk=0,rst=0,en=0,frame=0;always #5 clk=~clk;wire[9:0]x,y;wire moving,right;wire[15:0]rng;
boss1_motion d(.clk(clk),.reset_n(rst),.enable(en),.frame_pulse(frame),.initial_x(10'd196),.initial_y(10'd43),.player_x(10'd224),.x(x),.y(y),.moving(moving),.direction_right(right),.rng_state(rng));
integer f;reg[9:0]first_x;task tick;begin @(negedge clk);frame=1;@(negedge clk);frame=0;repeat(25)@(negedge clk);end endtask
initial begin #1;rst=0;#11;rst=1;en=1;tick;if(x!=196||y!=107)$fatal(1,"initial position");
for(f=1;f<180;f=f+1)begin tick;if(x!=196||y!=107)$fatal(1,"moved before frame 180");end
if(!moving)$fatal(1,"steering did not begin");first_x=x;for(f=0;f<60;f=f+1)begin tick;if(x<56||x>336||y<103||y>111)$fatal(1,"left movement bounds");end
if(x==first_x)$fatal(1,"did not move");if(moving)$fatal(1,"did not stop after 60 frames");
en=0;@(negedge clk);if(moving)$fatal(1,"phase exit");$display("PASS phase1 movement starts at 180 frames, lasts 60, stays in bounds");$finish;end
endmodule
