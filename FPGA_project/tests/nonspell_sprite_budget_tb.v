`timescale 1ns/1ps
module nonspell_sprite_budget_tb;
reg clk=0,rst=0,frame=0;always #5 clk=~clk;reg [2:0] phase=3;wire idle;
gpu_bullet_manager #(.N_BULLETS(512)) d(.i_clk_25M(clk),.i_rst_n(rst),.i_clear(1'b0),.i_frame_pulse(frame),.i_cur_x(10'd0),.i_cur_y(10'd0),.i_player_x(10'd208),.i_player_y(10'd400),.i_player_fx(7'd0),.i_player_fy(7'd0),.i_player_inv(1'b1),.i_fire_en(1'b0),.i_pattern_phase(phase),.i_boss_x(10'd224),.i_boss_y(10'd144),.i_vx_raw(16'sd0),.i_vy_raw(16'sd0),.i_card2_scatter_valid(6'd0),.i_card2_scatter_x(120'd0),.i_card2_scatter_y(120'd0),.i_card2_scatter_side(12'd0),.o_aim_x(),.o_aim_y(),.o_bullet_draw(),.o_bullet_frozen(),.o_hit_event(),.o_render_idle(idle),.o_stamp_valid(),.o_stamp_x(),.o_stamp_y(),.o_stamp_highlight(),.o_graze_event());
reg [146:0] bullet;integer i,cycles,j;
initial begin
 repeat(3)@(negedge clk);rst=1;@(negedge clk);d.state=0;d.r_phase=3;d.b_act={512{1'b1}};
 bullet={20'sd12800,20'sd12800,18'sd0,18'sd0,2'd0,8'd0,17'sd0,17'sd0,17'd0,10'd10};
 for(i=0;i<512;i=i+1)begin
 d.bullet_ram_lane[0].memory[i]=bullet[31:0];d.bullet_ram_lane[1].memory[i]=bullet[63:32];d.bullet_ram_lane[2].memory[i]=bullet[95:64];d.bullet_ram_lane[3].memory[i]=bullet[127:96];d.bullet_ram_lane[4].memory[i]=bullet[146:128];d.graze_clock[i]=0;d.graze_duration[i]=0;end
 frame=1;@(negedge clk);frame=0;cycles=0;while(!idle)begin @(negedge clk);cycles=cycles+1;if(cycles>1237500)$fatal(1,"60Hz deadline");end
 $display("PASS phase 3 512 blue 16x16 bullets: %0d clocks",cycles);$finish;
end
endmodule
