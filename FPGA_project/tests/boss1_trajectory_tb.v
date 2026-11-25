// Combinational motion comparison: output is consumed by check_boss1_trajectory.py.
`timescale 1ns/1ps
module boss1_all_tb;
reg clk=0;always #5 clk=~clk;
gpu_bullet_manager #(.N_BULLETS(128)) d(.i_clk_25M(clk),.i_rst_n(1'b1),.i_clear(1'b0),.i_frame_pulse(1'b0),.i_cur_x(10'd0),.i_cur_y(10'd0),.i_player_x(10'd0),.i_player_fx(7'd0),.i_player_fy(7'd0),.i_player_y(10'd0),.i_player_inv(1'b1),.i_fire_en(1'b1),.i_pattern_phase(3'd1),.i_boss_x(10'd224),.i_boss_y(10'd80),.i_vx_raw(16'd0),.i_vy_raw(16'd0),.i_card2_scatter_valid(6'd0),.i_card2_scatter_x(120'd0),.i_card2_scatter_y(120'd0),.i_card2_scatter_side(12'd0),.o_aim_x(),.o_aim_y(),.o_bullet_draw(),.o_bullet_frozen(),.o_hit_event(),.o_graze_event());
reg [146:0] q[0:95];integer i,j;
initial begin force d.spawn_total=96;
for(j=0;j<96;j=j+1)begin force d.spawn_cnt=96-j;#1;q[j]={d.w_spawn_x,d.w_spawn_y,18'sd0,18'sd0,2'd0,8'd0,d.boss1_ux,d.boss1_uy,17'd16384,10'd0};end
for(i=0;i<170;i=i+1)for(j=0;j<96;j=j+1)begin force d.bullet_q=q[j];#1;q[j]={d.next_x,d.next_y,d.next_vx,d.next_vy,d.next_mode,d.next_accel,d.next_dir_x,d.next_dir_y,d.next_speed,d.next_age};$display("SAMPLE %0d %0d %0d %0d",i,j,$signed(d.next_x),$signed(d.next_y));end
$finish;end
endmodule
