`timescale 1ns/1ps
module card2_curve_hit_tb;
reg [9:0] player_x=0,player_y=177;
curve_laser_shared_render d(.clk(1'b0),.reset_n(1'b0),.clear(1'b0),.frame_pulse(1'b0),.laser_index(),.read_offset(),.selected_active(1'b0),.selected_count(7'd0),.read_valid(1'b0),.read_x(20'sd0),.read_y(20'sd0),.scan_x(10'd0),.scan_y(10'd0),.player_x(player_x),.player_y(player_y),.player_invincible(1'b0),.draw(),.core(),.hit(),.busy());
initial begin
 d.draw_x=20'sd12800;d.draw_y=20'sd12800;
 player_x=192;#1;if(!d.player_overlap)$fatal(1,"touch at radius 6");
 player_x=193;#1;if(d.player_overlap)$fatal(1,"visible edge must not hit");
 player_x=179;#1;if(d.player_overlap)$fatal(1,"opposite visible edge must not hit");
 player_x=180;#1;if(!d.player_overlap)$fatal(1,"opposite inside boundary");
 $display("PASS curve collision stays inside visible width");$finish;
end
endmodule
