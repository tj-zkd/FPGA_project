`timescale 1ns/1ps
module card2_width_tb;
reg clk=0;always #50 clk=~clk;
reg [9:0] px=0,py=0;reg [6:0] fy=0;
boss_card2_engine d(.clk(clk),.reset_n(1'b0),.enable(1'b0),.frame_pulse(1'b0),.boss_x(10'd0),.boss_y(10'd0),.player_x(px),.player_fx(7'd0),.player_fy(fy),.player_y(py),.scan_x(10'd0),.scan_y(10'd0),.player_invincible(1'b0),.aim_x(17'sd0),.aim_y(17'sd0),.draw(),.hit(),.draw_color(),.scatter_valid(),.scatter_x(),.scatter_y(),.scatter_side(),.render_busy());
integer i;
initial begin
 #1;
 if(d.beam_width(20)!=0 || d.beam_width(35)!=12 || d.beam_width(50)!=24 || d.beam_width(110)!=24 || d.beam_width(139)!=0) $fatal(1,"warmup, hold or fade width");
 for(i=0;i<6;i=i+1) begin d.beam_active_q[i]=0; d.emitter_active[i]=0; end
 d.beam_active_q[0]=1;d.beam_side_q[0]=0;d.beam_half_q[0]=24;d.beam_draw_half_q[0]=7;d.beam_dx_q[0]=10;d.beam_length_q[0]=512;
 d.beam_dy_q[0]=-7;#1;if(!d.beam_draw_hit[0])$fatal(1,"visual left edge");
 d.beam_dy_q[0]=6;#1;if(!d.beam_draw_hit[0])$fatal(1,"visual right edge");
 d.beam_dy_q[0]=7;#1;if(d.beam_draw_hit[0])$fatal(1,"outside visual edge");
 // Horizontal beam at (100,100); hitbox center is player+(14,23).
 d.emitter_active[0]=1;d.emitter_age[0]=60;d.emitter_side[0]=0;d.emitter_x[0]=100*64;d.emitter_y[0]=100*64;
 px=100;py=81;#1;if(!d.direct_hit)$fatal(1,"inside collision"); // center y=104
 fy=64;#1;if(!d.direct_hit)$fatal(1,"fractional boundary inside");
 fy=65;#1;if(d.direct_hit)$fatal(1,"fractional boundary outside");
 fy=0;py=82;#1;if(d.direct_hit || !d.beam_graze_active[0])$fatal(1,"outside collision / graze"); // center y=105
 py=100;#1;if(d.beam_graze_active[0])$fatal(1,"outside graze");
 d.emitter_age[0]=110;#1;if(d.direct_hit)$fatal(1,"fade collision");
 $display("PASS fixed laser width, warmup/fade and narrow collision width");$finish;
end
endmodule
