`timescale 1ns/1ps
module nonspell_blue_pixel_tb;
reg clk=0,rst=0;reg [2:0] phase=3;reg [9:0] x=0,y=0;wire draw,bright;always #5 clk=~clk;
gpu_bullet_manager #(.N_BULLETS(2)) d(.i_clk_25M(clk),.i_rst_n(rst),.i_clear(1'b0),.i_frame_pulse(1'b0),.i_cur_x(x),.i_cur_y(y),.i_player_x(10'd0),.i_player_y(10'd0),.i_player_fx(7'd0),.i_player_fy(7'd0),.i_player_inv(1'b1),.i_fire_en(1'b0),.i_pattern_phase(phase),.i_boss_x(10'd0),.i_boss_y(10'd0),.i_vx_raw(16'sd0),.i_vy_raw(16'sd0),.i_card2_scatter_valid(6'd0),.i_card2_scatter_x(120'd0),.i_card2_scatter_y(120'd0),.i_card2_scatter_side(12'd0),.o_aim_x(),.o_aim_y(),.o_bullet_draw(draw),.o_bullet_frozen(bright),.o_hit_event(),.o_render_idle(),.o_stamp_valid(),.o_stamp_x(),.o_stamp_y(),.o_stamp_highlight(),.o_graze_event());
integer i,j;task read_at(input integer xx,yy,input [1:0] expected);begin x=xx;y=yy;repeat(4)@(negedge clk);if({bright,draw}!==expected)$fatal(1,"phase %0d pixel %0d,%0d got %b%b",phase,x,y,bright,draw);end endtask
initial begin
 repeat(3)@(negedge clk);rst=1;
 for(j=0;j<2;j=j+1)begin
 phase=j?5:3;@(negedge clk);d.r_phase=phase;d.state=4;d.ptr=0;d.px_cnt=0;d.b_act=1;
 force d.b_x=20'sd12800;force d.b_y=20'sd12800;force d.b_mode=0;
 for(i=0;i<16;i=i+1)begin d.vram[(192-16+i)*384+(192-32)]=0;d.vram[(192-16+i)*384+(200-32)]=0;end
 wait(d.state==0);repeat(4)@(negedge clk);
 read_at(200,200,2'b11);read_at(192,192,2'b00);read_at(192,200,2'b01);
 end
 $display("PASS phase 3/5 rendered VRAM blue edge, white center and transparency");$finish;
end
initial begin #1000000;$fatal(1,"timeout");end
endmodule
