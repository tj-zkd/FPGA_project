`timescale 1ns/1ps
module gpu_collision_unified_tb;
reg clk=0,rst=0,inv=0;reg [2:0] phase=4;always #5 clk=~clk;wire hit;
gpu_bullet_manager #(.N_BULLETS(2)) d(.i_clk_25M(clk),.i_rst_n(rst),.i_clear(1'b0),.i_frame_pulse(1'b0),.i_cur_x(10'd0),.i_cur_y(10'd0),.i_player_x(10'd100),.i_player_fx(7'd0),.i_player_fy(7'd0),.i_player_y(10'd100),.i_player_inv(inv),.i_fire_en(1'b0),.i_pattern_phase(phase),.i_boss_x(10'd0),.i_boss_y(10'd0),.i_vx_raw(16'sd0),.i_vy_raw(16'sd0),.i_card2_scatter_valid(6'd0),.i_card2_scatter_x(120'd0),.i_card2_scatter_y(120'd0),.i_card2_scatter_side(12'd0),.o_aim_x(),.o_aim_y(),.o_bullet_draw(),.o_bullet_frozen(),.o_hit_event(hit),.o_render_idle(),.o_stamp_valid(),.o_stamp_x(),.o_stamp_y(),.o_stamp_highlight(),.o_graze_event());
task prepare(input integer delta,input integer immortal);
begin @(negedge clk);rst=0;@(negedge clk);rst=1;inv=immortal;force d.r_phase=4;force d.state=3;d.ptr=0;d.b_act=1;force d.b_age=10'd10;force d.b_x=20'sd7296+delta;force d.b_y=20'sd7872;force d.b_dir_x=0;force d.b_dir_y=0;force d.b_speed=0;force d.b_vx=0;force d.b_vy=0;force d.b_mode=0;@(negedge clk);end endtask
initial begin
 prepare(256,0);if(!hit || d.b_act[0])$fatal(1,"inside");
 prepare(288,0);if(hit || !d.b_act[0])$fatal(1,"outside");
 prepare(0,1);if(hit || !d.b_act[0])$fatal(1,"invincibility");
 $display("PASS normal collision, subpixel edge, invincibility keeps bullet");$finish;
end
endmodule
