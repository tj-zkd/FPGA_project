`timescale 1ns/1ps
module card2_curve_hit_tb;
reg [9:0] player_x=204,player_y=177;
curve_laser_shared_render d(.clk(1'b0),.reset_n(1'b0),.clear(1'b0),.frame_pulse(1'b0),.laser_index(),.read_offset(),.selected_active(1'b0),.selected_count(7'd0),.read_valid(1'b0),.read_x(20'sd12800),.read_y(20'sd12800),.scan_x(10'd0),.scan_y(10'd0),.player_x(player_x),.player_fx(7'd0),.player_fy(7'd0),.player_y(player_y),.player_invincible(1'b0),.draw(),.core(),.hit(),.busy());
initial begin
 d.previous_x=20'sd13568;d.previous_y=20'sd12800;d.previous_valid=1;d.read_offset=2;d.midpoint_pass=0;
 player_y=181;#1;if(!d.player_overlap)$fatal(1,"segment interior radius 4");
 player_y=182;#1;if(d.player_overlap || !d.player_near_laser)$fatal(1,"outer graze");
 player_y=172;#1;if(d.player_overlap)$fatal(1,"opposite edge");
 player_y=155;#1;if(d.player_near_laser)$fatal(1,"outside graze");
 player_y=173;#1;if(!d.player_overlap)$fatal(1,"opposite inner edge");
 d.read_offset=1;#1;if(d.player_overlap)$fatal(1,"initial 16 units must not hit");
 $display("PASS curve segment contact, visible margin, initial exclusion");$finish;
end
endmodule
