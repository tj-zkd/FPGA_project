`timescale 1ns/1ps
module graze_interval_tb;
reg clk=0,rst=0;always #5 clk=~clk;wire graze;
gpu_bullet_manager #(.N_BULLETS(2)) d(.i_clk_25M(clk),.i_rst_n(rst),.i_clear(1'b0),.i_frame_pulse(1'b0),.i_cur_x(10'd0),.i_cur_y(10'd0),.i_player_x(10'd100),.i_player_y(10'd100),.i_player_fx(7'd0),.i_player_fy(7'd0),.i_player_inv(1'b0),.i_fire_en(1'b0),.i_pattern_phase(3'd4),.i_boss_x(10'd0),.i_boss_y(10'd0),.i_vx_raw(16'sd0),.i_vy_raw(16'sd0),.i_card2_scatter_valid(6'd0),.i_card2_scatter_x(120'd0),.i_card2_scatter_y(120'd0),.i_card2_scatter_side(12'd0),.o_aim_x(),.o_aim_y(),.o_bullet_draw(),.o_bullet_frozen(),.o_hit_event(),.o_render_idle(),.o_stamp_valid(),.o_stamp_x(),.o_stamp_y(),.o_stamp_highlight(),.o_graze_event(graze));
integer i,n;
initial begin
 repeat(2)@(negedge clk);rst=1;force d.r_phase=4;force d.state=3;force d.ptr=0;d.b_act=1;d.graze_clock[0]=0;d.graze_duration[0]=0;
 force d.b_age=10'd10;force d.b_x=20'sd7936;force d.b_y=20'sd7872;force d.b_dir_x=0;force d.b_dir_y=0;force d.b_speed=0;force d.b_vx=0;force d.b_vy=0;force d.b_mode=0;
 n=0;for(i=1;i<=91;i=i+1)begin @(negedge clk);if(graze)begin n=n+1;if(i!=1 && i!=61 && i!=91)$fatal(1,"unexpected graze %0d",i);end end
 if(n!=3)$fatal(1,"graze count %0d",n);$display("PASS graze events at contacts 1, 61, 91");$finish;
end
endmodule
