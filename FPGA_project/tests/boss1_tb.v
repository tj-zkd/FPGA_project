`timescale 1ns/1ps
module boss1_tb;
 reg clk=0,rst=0,frame=0;always #5 clk=~clk;
 gpu_bullet_manager #(.N_BULLETS(128)) d(.i_clk_25M(clk),.i_rst_n(rst),.i_clear(1'b0),.i_frame_pulse(frame),.i_cur_x(10'd0),.i_cur_y(10'd0),.i_player_x(10'd200),.i_player_fx(7'd0),.i_player_fy(7'd0),.i_player_y(10'd400),.i_player_inv(1'b1),.i_fire_en(1'b1),.i_pattern_phase(3'd1),.i_boss_x(10'd224),.i_boss_y(10'd80),.i_vx_raw(16'd0),.i_vy_raw(16'd0),.i_card2_scatter_valid(6'd0),.i_card2_scatter_x(120'd0),.i_card2_scatter_y(120'd0),.i_card2_scatter_side(12'd0),.o_aim_x(),.o_aim_y(),.o_bullet_draw(),.o_bullet_frozen(),.o_hit_event(),.o_graze_event());
integer n,i;
initial begin #1;rst=0;#11;rst=1;wait(d.state==0&&d.r_phase==1);@(negedge clk);d.pattern_timer=60;frame=1;@(negedge clk);frame=0;wait(d.state==0);@(negedge clk);n=0;for(i=0;i<128;i=i+1)if(d.b_act[i])n=n+1;if(n!=96)$fatal(1,"expected 96 active bullets: %0d",n);$display("PASS first nonspell 96-bullet wave");$finish;end
initial begin #10000000;$fatal(1,"timeout");end
endmodule
