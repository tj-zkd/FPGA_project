`timescale 1ns/1ps
module card1_collision_tb;
reg clk=0,rst=0,en=0,inv=0;reg[9:0] px=0,py=0;always #5 clk=~clk;wire hit;
boss_card1_engine #(.N(16)) d(.clk(clk),.reset_n(rst),.enable(en),.external_mode(1'b0),.external_idle(1'b0),.external_pixel_valid(1'b0),.external_highlight(1'b0),.external_x(9'd0),.external_y(9'd0),.frame_pulse(1'b0),.boss_x(10'd224),.boss_y(10'd80),.player_x(px),.player_fx(7'd0),.player_fy(7'd0),.player_y(py),.scan_x(10'd0),.scan_y(10'd0),.player_invincible(inv),.rng_seed(16'h1234),.draw(),.color(),.hit(hit),.busy(),.overflow(),.missed_frame());
task check(input integer ax,ay,len,expected);begin
 @(negedge clk);rst=0;en=0;@(negedge clk);rst=1;en=1;px=ax-14;py=ay-23;@(negedge clk);
 d.state=6;d.ptr=0;d.active[0]=1;d.obj={20'sd0,20'sd0,17'sd16384,17'sd0,9'd100,2'd1};d.xq=20'sd6400;d.yq=20'sd6400;d.lenq=len*64;d.stamp=0;
 @(negedge clk);if(hit!==expected)$fatal(1,"x=%0d y=%0d len=%0d expected=%0d actual=%0d",ax,ay,len,expected,hit);
end endtask
initial begin check(105,100,100,0);check(110,100,100,1);check(150,104,100,1);check(150,105,100,0);check(190,100,100,1);check(192,100,100,0);check(105,100,16,0);inv=1;check(150,100,100,0);$display("PASS moving laser collision width, trimmed ends, short beam, invincibility");$finish;end
endmodule
