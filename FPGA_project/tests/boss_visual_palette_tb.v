`timescale 1ns/1ps
module boss_visual_palette_tb;
reg clk=0;always #5 clk=~clk;reg [2:0] phase=3;wire [11:0] c;
gpu_bullet_manager #(.N_BULLETS(2)) g(.i_clk_25M(clk),.i_rst_n(1'b0),.i_clear(1'b0),.i_frame_pulse(1'b0),.i_cur_x(10'd0),.i_cur_y(10'd0),.i_player_x(10'd0),.i_player_y(10'd0),.i_player_fx(7'd0),.i_player_fy(7'd0),.i_player_inv(1'b0),.i_fire_en(1'b0),.i_pattern_phase(phase),.i_boss_x(10'd0),.i_boss_y(10'd0),.i_vx_raw(16'sd0),.i_vy_raw(16'sd0),.i_card2_scatter_valid(6'd0),.i_card2_scatter_x(120'd0),.i_card2_scatter_y(120'd0),.i_card2_scatter_side(12'd0),.o_aim_x(),.o_aim_y(),.o_bullet_draw(),.o_bullet_frozen(),.o_hit_event(),.o_render_idle(),.o_stamp_valid(),.o_stamp_x(),.o_stamp_y(),.o_stamp_highlight(),.o_graze_event());
boss_card1_engine #(.N(2)) c1(.clk(clk),.reset_n(1'b0),.enable(1'b1),.frame_pulse(1'b0),.external_mode(1'b0),.external_idle(1'b0),.external_pixel_valid(1'b0),.external_highlight(1'b0),.external_x(9'd0),.external_y(9'd0),.external_start(),.boss_x(10'd0),.boss_y(10'd0),.player_x(10'd0),.player_y(10'd0),.player_fx(7'd0),.player_fy(7'd0),.scan_x(10'd0),.scan_y(10'd0),.player_invincible(1'b1),.rng_seed(16'd0),.draw(),.color(c),.opacity(),.hit(),.graze(),.busy(),.overflow(),.missed_frame());
integer j,n; initial begin
 for(j=3;j<=5;j=j+2)begin phase=j;#1;if(!g.large_stamp)$fatal(1,"wrong size");n=0;for(integer i=0;i<256;i=i+1)if(g.BLUE_ORB_MASK[i])n=n+1;if(n<140 || n>220 || g.BLUE_ORB_MASK[0] || !g.BLUE_ORB_HIGHLIGHT[8*16+8])$fatal(1,"sprite mask");end
 force c1.beam_tip=0;force c1.kind=0;force c1.highlight=0;#1;if(c1.spell_palette_index!==2)$fatal(1,"large group index");
 force c1.kind=2;#1;if(c1.spell_palette_index!==5)$fatal(1,"small group index");
 force c1.highlight=1;#1;if(c1.spell_palette_index!==6)$fatal(1,"highlight index");
 force c1.full_pixel=2;#1;if(c!==12'h68f)$fatal(1,"large blue");
 force c1.full_pixel=5;#1;if(c!==12'hf88)$fatal(1,"small red");
 force c1.full_pixel=3;#1;if(c!==12'hfff)$fatal(1,"white center");
 if(c1.ORB_MASK!==g.BLUE_ORB_MASK || c1.ORB_HIGHLIGHT!==g.BLUE_ORB_HIGHLIGHT)$fatal(1,"type5 resource mask");
 $display("PASS nonspell sprite size/shape, spell blue/red/white palette and texture masks");$finish;
end
endmodule
