`timescale 1ns/1ps
module card1_directions_tb;
reg clk=0,rst=0,en=0,frame=0;always #5 clk=~clk;wire busy;
boss_card1_engine d(.clk(clk),.reset_n(rst),.enable(en),.external_mode(1'b0),.external_idle(1'b0),.external_pixel_valid(1'b0),.external_highlight(1'b0),.external_x(9'd0),.external_y(9'd0),.frame_pulse(frame),.boss_x(10'd224),.boss_y(10'd80),.player_x(10'd208),.player_fx(7'd0),.player_fy(7'd0),.player_y(10'd400),.scan_x(10'd0),.scan_y(10'd0),.player_invincible(1'b1),.rng_seed(16'h1234),.draw(),.color(),.hit(),.busy(busy),.overflow(),.missed_frame());
integer i;initial begin #1;rst=0;#11;rst=1;en=1;@(negedge clk);d.wait_frames=0;frame=1;@(negedge clk);frame=0;wait(!busy);@(negedge clk);
$display("BASE %0d",d.base_angle);for(i=0;i<96;i=i+1)$display("DIRECTION %0d %0d %0d",i,$signed(d.objects[i][44:28]),$signed(d.objects[i][27:11]));$finish;end
endmodule
