`timescale 1ns/1ps
// Circle overlap: distance squared is less than the square of the combined radii.
// Bullet coordinates are Q6; the player's fractional coordinates use Q7.
module player_bullet_collision(
 input wire signed [19:0] bullet_x,bullet_y,
 input wire [9:0] player_x,player_y,
 input wire [6:0] player_fx,player_fy,
 input wire [1:0] radius_kind,
 output wire hit,graze
);
 wire signed [22:0] dx=$signed({bullet_x,1'b0})-$signed({1'b0,player_x+10'd14,player_fx});
 wire signed [22:0] dy=$signed({bullet_y,1'b0})-$signed({1'b0,player_y+10'd23,player_fy});
 wire near=dx>=-23'sd5888 && dx<=23'sd5888 && dy>=-23'sd5888 && dy<=23'sd5888;
 wire signed [14:0] dx_small=dx[14:0],dy_small=dy[14:0];
 wire [30:0] distance2=dx_small*dx_small+dy_small*dy_small;
 // Q7 pixel radii: player 96 (0.75 px), bullets 896, 1536, or 512.
 wire [30:0] hit_limit=radius_kind==1 ? 31'd984064 : radius_kind==2 ? 31'd2663424 : 31'd369664;
 wire [30:0] graze_limit=radius_kind==1 ? 31'd29704192 : radius_kind==2 ? 31'd31260672 : 31'd29163520;
 assign hit=near && distance2<hit_limit;
 assign graze=near && !hit && distance2<graze_limit;
endmodule
