`timescale 1ns/1ps
module curve_dense_tb;
 reg clk=0,rst=0,frame=0,clear=0;
 always #5 clk=~clk;
 reg [9:0] x=0,y=0;
 wire busy,draw,core;
 reg [9:0] cx=201,cy=199;
 wire signed [19:0] rx={4'b0,cx,6'b0},ry={4'b0,cy,6'b0};
 curve_laser_shared_render d(.clk(clk),.reset_n(rst),.clear(clear),.frame_pulse(frame),
  .selected_active(1'b1),.selected_count(7'd64),.read_valid(1'b1),.read_x(rx),.read_y(ry),
  .scan_x(x),.scan_y(y),.player_invincible(1'b1),.player_x(10'd0),.player_y(10'd0),
  .player_fx(7'd0),.player_fy(7'd0),.draw(draw),.core(core),.busy(busy));
 integer cycles,i,j,dist2;
 task pulse;begin frame=1;@(negedge clk);frame=0;end endtask
 task wait_idle;begin
  cycles=0;while(busy)begin @(negedge clk);cycles=cycles+1;if(cycles>420000)$fatal(1,"over budget");end
 end endtask
 task check_disk(input integer xx,input integer yy);begin
  for(i=-9;i<=9;i=i+1)for(j=-9;j<=9;j=j+1)begin
   x=xx+i;y=yy+j;dist2=i*i+j*j;
   @(negedge clk);if(draw!==(dist2<=49)||core!==(dist2<=9))$fatal(1,"pixel mismatch %d %d",i,j);
  end
 end endtask
 initial begin
  repeat(4)@(negedge clk);rst=1;wait_idle;pulse;wait_idle;
  $display("24 x 64 histories %d clocks",cycles);
  cx=210;cy=214;pulse;check_disk(201,199);wait_idle;
  pulse;check_disk(210,214);
  clear=1;@(negedge clk);if(draw || core)$fatal(1,"clear failed");
  $display("PASS full resolution laser coverage and swaps");$finish;
 end
endmodule
