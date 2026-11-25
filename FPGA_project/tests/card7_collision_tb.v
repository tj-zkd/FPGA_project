`timescale 1ns/1ps
module card7_collision_tb;
reg clk=0,rst=0,en=0,inv=0;wire hit;always #5 clk=~clk;
boss_card7_engine d(.clk(clk),.reset_n(rst),.enable(en),.frame_pulse(1'b0),.boss_x(10'd224),.boss_y(10'd80),.boss_hp(10'd100),.player_x(10'd210),.player_fx(7'd0),.player_fy(7'd0),.player_y(10'd77),.scan_x(10'd0),.scan_y(10'd0),.player_invincible(inv),.draw(),.color(),.hit(hit),.busy(),.overflow(),.missed_frame());
task check(input integer dx,dy,input integer typ,age,input integer expected);begin
 @(negedge clk);rst=0;en=0;@(negedge clk);rst=1;en=1;@(negedge clk);
 d.state=4;d.ptr=0;d.active[0]=1;d.bx[0]=(224+dx)*8192;d.by[0]=(100+dy)*8192;d.vx[0]=0;d.vy[0]=0;d.bullet_age[0]=age;d.kind[0]=typ;
 @(negedge clk);if(hit!==expected)$fatal(1,"dx=%0d dy=%0d typ=%0d age=%0d expected %0d got %0d",dx,dy,typ,age,expected,hit);
 end endtask
initial begin check(0,0,0,14,0);check(4,1,0,15,1);check(4,2,0,15,0);check(7,1,3,15,1);check(7,2,3,15,0);inv=1;check(0,0,0,15,0);$display("PASS birth collision gate, circle radii, invincibility");$finish;end
endmodule
