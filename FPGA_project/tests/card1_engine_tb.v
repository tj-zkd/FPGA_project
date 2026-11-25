`timescale 1ns/1ps
module card1_engine_tb;
reg clk=0,rst=0,en=0,frame=0;always #5 clk=~clk;
wire busy,draw,hit,overflow,missed;wire [11:0] color;
boss_card1_engine #(.N(512)) d(.clk(clk),.reset_n(rst),.enable(en),.external_mode(1'b0),.external_idle(1'b0),.external_pixel_valid(1'b0),.external_highlight(1'b0),.external_x(9'd0),.external_y(9'd0),.frame_pulse(frame),.boss_x(10'd224),.boss_y(10'd80),.player_x(10'd208),.player_fx(7'd0),.player_fy(7'd0),.player_y(10'd400),.scan_x(10'd224),.scan_y(10'd80),.player_invincible(1'b1),.rng_seed(16'h1234),.draw(draw),.color(color),.hit(hit),.busy(busy),.overflow(overflow),.missed_frame(missed));
integer i,n,lasers,cycles,beam_pixels;reg signed [16:0] dirx,diry;integer error_x,error_y;
task tick;begin @(negedge clk);frame=1;@(negedge clk);frame=0;cycles=0;while(busy)begin @(negedge clk);cycles=cycles+1;if(cycles>1230000)$fatal(1,"missed 60Hz");end end endtask
initial begin #1;rst=0;#11;rst=1;en=1;@(negedge clk);d.wait_frames=0;tick;
n=0;lasers=0;for(i=0;i<512;i=i+1)if(d.active[i])begin n=n+1;if(d.objects[i][0])lasers=lasers+1;end
if(n!=96||lasers!=48)$fatal(1,"wave expected 48+48: %0d %0d",n,lasers);
for(i=0;i<512;i=i+1)if(d.active[i])begin
 dirx=$signed(d.objects[i][44:28]);diry=$signed(d.objects[i][27:11]);
 error_x=dirx*dirx+diry*diry-268435456;if(error_x<0)error_x=-error_x;
 if(error_x>300000)$fatal(1,"direction unit vector length");
end
for(i=0;i<512;i=i+1)if(d.active[i])d.objects[i][10:2]=75;
tick;if(overflow||missed)$fatal(1,"capacity/deadline");
beam_pixels=0;for(i=0;i<43008;i=i+1)if(d.bank ? d.bmp0[i][4] && !d.bmp0[i][3] : d.bmp1[i][4] && !d.bmp1[i][3])beam_pixels=beam_pixels+1;
if(beam_pixels<100)$fatal(1,"no laser pixels rendered: %0d",beam_pixels);
for(i=0;i<512;i=i+1)if(d.active[i] && d.objects[i][0] && d.objects[i][10:2]!=76)$fatal(1,"trace age");
$display("PASS 48 paired bullets/lasers and trace conversion; %0d cycles",cycles);
for(i=0;i<512;i=i+1)begin d.active[i]=1;d.objects[i]=d.objects[1];d.objects[i][10:2]=75;end
tick;if(cycles>=1230000 || missed)$fatal(1,"full frame budget");
$display("PASS 512 lasers full render: %0d cycles",cycles);
en=0;@(negedge clk);if(d.active!=0||draw||hit)$fatal(1,"phase clear");$finish;end
endmodule
