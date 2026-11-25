`timescale 1ns/1ps
module player_bullet_collision_tb;
reg signed [19:0] bx,by; reg [6:0] fx=0,fy=0; reg [1:0] kind;wire hit,graze;
player_bullet_collision d(.bullet_x(bx),.bullet_y(by),.player_x(10'd100),.player_fx(fx),.player_fy(fy),.player_y(10'd100),.radius_kind(kind),.hit(hit),.graze(graze));
task check(input integer dx,input integer dy,input integer k,input integer expected);
 begin bx=(114*64)+dx;by=(123*64)+dy;kind=k;#1;if({hit,graze}!==expected)$fatal(1,"dx=%0d dy=%0d type=%0d got=%b%b",dx,dy,k,hit,graze);end
endtask
initial begin
 check(0,0,0,2);check(256,128,0,1);check(255,128,0,2); // exactly sqrt(20) is graze
 check(0,0,1,2);check(448,128,1,1);check(447,128,1,2); // sqrt(53)
 check(768,128,2,1);check(767,128,2,2); // sqrt(148)
 check(42*64,0,0,1);check(43*64,0,0,0);check(-42*64,0,0,1);
 fx=1;check(256,128,0,2); fx=0;check(256,128,0,1);
 $display("PASS source circle radius, strict boundary, subpixel, graze, all sizes");$finish;
end
endmodule
