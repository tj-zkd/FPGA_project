`timescale 1ns/1ps
module steering_tb;
reg clk=0,rst=0,en=0,frame=0;reg[9:0]player=0;wire[9:0]x,y;wire moving,right;wire[15:0]rng;always #5 clk=~clk;
boss1_motion d(.clk(clk),.reset_n(rst),.enable(en),.frame_pulse(frame),.initial_x(10'd196),.initial_y(10'd43),.player_x(player),.x(x),.y(y),.moving(moving),.direction_right(right),.rng_state(rng));
integer i,cx,cy,pl;
initial begin for(i=0;i<8;i=i+1)begin
case(i)0:begin cx=224;cy=144;pl=224;end 1:begin cx=120;cy=144;pl=224;end 2:begin cx=330;cy=144;pl=224;end 3:begin cx=224;cy=140;pl=224;end 4:begin cx=224;cy=148;pl=224;end 5:begin cx=224;cy=144;pl=400;end 6:begin cx=170;cy=144;pl=150;end 7:begin cx=280;cy=144;pl=300;end endcase
#1;rst=0;en=0;#10;rst=1;en=1;@(negedge clk);d.initialized=1;d.pos_x=(cx-28)*8192;d.pos_y=(cy-37)*8192;d.rng_state=16'h1234+i*7919;player=pl;#1;$display("%0d %0d %0d",i,d.seed_after,$signed(d.candidate));end $finish;end
endmodule
