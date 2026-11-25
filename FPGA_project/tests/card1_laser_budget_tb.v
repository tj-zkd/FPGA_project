`timescale 1ns/1ps
module card1_laser_budget_tb;
reg clk=0,rst=0,en=0,frame=0;always #5 clk=~clk;wire busy,overflow,missed;
boss_card1_engine d(.clk(clk),.reset_n(rst),.enable(en),.frame_pulse(frame),.external_mode(1'b0),.external_idle(1'b0),.external_pixel_valid(1'b0),.external_highlight(1'b0),.external_x(9'd0),.external_y(9'd0),.external_start(),.boss_x(10'd224),.boss_y(10'd144),.player_x(10'd208),.player_y(10'd400),.player_fx(7'd0),.player_fy(7'd0),.scan_x(10'd0),.scan_y(10'd0),.player_invincible(1'b1),.rng_seed(16'd1),.draw(),.color(),.opacity(),.hit(),.graze(),.busy(busy),.overflow(overflow),.missed_frame(missed));
integer i,cycles;initial begin
 repeat(3)@(negedge clk);rst=1;en=1;repeat(4)@(negedge clk);d.state=0;d.active={512{1'b1}};d.wait_frames=100;
 for(i=0;i<512;i=i+1)begin d.objects_xy[i]={20'sd12800,20'sd12800};d.objects_dir[i]={17'sd16384,17'sd0};d.objects_meta[i]={9'd150,2'd1};d.graze_clock[i]=0;d.graze_duration[i]=0;d.laser_graze_age[i]=0;end
 frame=1;@(negedge clk);frame=0;cycles=0;
 while(busy)begin @(negedge clk);cycles=cycles+1;if(cycles>1237500)$fatal(1,"60Hz deadline exceeded");end
 if(overflow||missed)$fatal(1,"engine overflow");$display("PASS 512 fine lasers: %0d clocks within 1237500-clock frame",cycles);$finish;
end
endmodule
