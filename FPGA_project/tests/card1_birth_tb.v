`timescale 1ns/1ps
module card1_birth_tb;
reg clk=0,rst=0,en=0,frame=0;always #5 clk=~clk;wire busy,missed;
boss_card1_engine #(.N(512)) d(.clk(clk),.reset_n(rst),.enable(en),.external_mode(1'b0),.external_idle(1'b0),.external_pixel_valid(1'b0),.external_highlight(1'b0),.external_x(9'd0),.external_y(9'd0),.frame_pulse(frame),.boss_x(10'd224),.boss_y(10'd80),.player_x(10'd208),.player_fx(7'd0),.player_fy(7'd0),.player_y(10'd400),.scan_x(10'd224),.scan_y(10'd80),.player_invincible(1'b1),.rng_seed(16'h1234),.draw(),.color(),.opacity(),.hit(),.busy(busy),.overflow(),.missed_frame(missed));
integer i,n,cycles;task tick;begin @(negedge clk);frame=1;@(negedge clk);frame=0;cycles=0;while(busy)begin @(negedge clk);cycles=cycles+1;if(cycles>1230000)$fatal(1,"60Hz deadline exceeded");end end endtask
initial begin #1;rst=0;#11;rst=1;en=1;@(negedge clk);d.wait_frames=154;
for(i=0;i<512;i=i+1)begin d.active[i]=1;d.objects[i]={20'sd14336,20'sd5120,17'sd16384,17'sd0,9'd2,2'd0};end
tick;if(missed)$fatal(1,"missed frame");n=0;for(i=0;i<43008;i=i+1)if(d.bank ? d.bmp0[i][4] : d.bmp1[i][4])n=n+1;
if(n<100)$fatal(1,"spawn texture not rendered: %0d",n);if(cycles<690000)$fatal(1,"not a full birth workload: %0d",cycles);
$display("PASS 512 visible birth sprites, %0d cycles, %0d bitmap pixels",cycles,n);
for(i=0;i<512;i=i+1)begin d.active[i]=1;d.objects[i]={20'sd14336,20'sd5120,17'sd16384,17'sd0,9'd0,2'd0};end
tick;if(missed || cycles>1230000 || cycles<1070000)$fatal(1,"worst birth-frame budget: %0d",cycles);
$display("PASS 512 maximum-size birth sprites, %0d cycles",cycles);$finish;end
endmodule
