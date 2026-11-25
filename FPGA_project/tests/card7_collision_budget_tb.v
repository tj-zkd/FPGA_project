`timescale 1ns/1ps
module card7_collision_budget_tb;
reg clk=0,rst=0,en=0,frame=0;always #5 clk=~clk;wire busy,overflow,missed;
boss_card7_engine d(.clk(clk),.reset_n(rst),.enable(en),.frame_pulse(frame),.boss_x(10'd224),.boss_y(10'd144),.player_x(10'd208),.player_y(10'd400),.player_fx(7'd0),.player_fy(7'd0),.scan_x(10'd0),.scan_y(10'd0),.boss_hp(10'd100),.player_invincible(1'b1),.draw(),.color(),.hit(),.graze(),.busy(busy),.overflow(overflow),.missed_frame(missed));
integer i,cycles;initial begin
 repeat(3)@(negedge clk);rst=1;en=1;@(negedge clk);d.active={1024{1'b1}};
 for(i=0;i<1024;i=i+1)begin d.bullet_store[i]={27'sd1835008,27'sd1638400,18'sd0,18'sd0,8'd20,2'd0,3'd0};d.graze_clock[i]=0;d.graze_duration[i]=0;end
 frame=1;@(negedge clk);frame=0;cycles=0;
 while(busy)begin @(negedge clk);cycles=cycles+1;if(cycles>1237500)$fatal(1,"exceeded 60Hz frame budget");end
 if(overflow||missed)$fatal(1,"engine overflow");$display("PASS 1024 projectiles, %0d clocks within 1237500-clock 60Hz frame",cycles);$finish;
end
endmodule
