`timescale 1ns/1ps
module card2_ip_tb;
 reg clk=0,rst=0,en=0,frame=0,miss=0; reg [9:0] hp=200;
 wire busy,overflow,missed,draw,hit;
 wire start,done;wire [15:0] angle;wire [31:0] result;
 wire [17:0] ax,bx,ay,by;wire [47:0] cx,cy,xp,yp;
 always #5 clk=~clk;
 uart_ps_trig_0 trig(.aclk(clk),.aresetn(rst),.s_axis_phase_tvalid(start),.s_axis_phase_tdata(angle),.m_axis_dout_tvalid(done),.m_axis_dout_tdata(result));
 uart_ps_mac_x_0 mx(.CLK(clk),.A(ax),.B(bx),.C(cx),.P(xp));
 uart_ps_mac_y_0 my(.CLK(clk),.A(ay),.B(by),.C(cy),.P(yp));
 reg [9:0] sx=0,sy=0;
 touhou_core #(.DDR_VIDEO(1)) d(.rv_ready(1'b0),.rv_count(8'd0),.copy_addr(16'b0),.hp_pixel(20'b0),.pixel_clk(clk),.reset_n(rst),.textures_ready(1'b0),
 .rot_start(start),.rot_angle(angle),.rot_done(done),.rot_result(result),
 .mac_x_A(ax),.mac_x_B(bx),.mac_x_C(cx),.mac_x_P(xp),
 .mac_y_A(ay),.mac_y_B(by),.mac_y_C(cy),.mac_y_P(yp),
 .scan_x(sx),.scan_y(sy),.scan_en(1'b1),.scan_vs(1'b0),
 .i_btn_up(1'b0),.i_btn_down(1'b0),.i_btn_left(1'b0),.i_btn_right(1'b0),.i_btn_start(1'b0),.i_btn_slow(1'b0));
task tick;begin
 @(negedge clk);force d.w_frame_pulse=1;@(negedge clk);release d.w_frame_pulse;
 repeat(110)@(negedge clk);wait(d.u_gpu_ebul.state==0 && !d.w_card2_render_busy);#1;
end endtask
integer i,n;
integer misses=0;
always @(posedge clk)if(d.miss_clear)begin misses=misses+1;$display("MISS raised at %d",i);end
initial begin
 repeat(10)@(negedge clk);rst=1;wait(d.trig_ready);repeat(4)@(negedge clk);if(!$test$plusargs("contact"))force d.w_player_invincible=1;force d.game_state=0;force d.r_boss_phase=4;force d.r_boss_hp=100;force d.r_boss_x=196;force d.r_boss_y=413;force d.w_card2_aim_x=0;force d.w_card2_aim_y=16384;
 wait(d.u_gpu_ebul.state==0 && d.u_gpu_ebul.r_phase==4 && !d.w_card2_render_busy);
 @(negedge clk);d.u_card2.u_schedule.remaining=0;tick;
 if(!d.u_card2.seed_active[0])$fatal(1,"seed missing");
 tick;tick;tick;tick;if(!d.u_card2.emitter_active[0])$fatal(1,"boundary missing");
 tick;n=0;for(i=0;i<512;i=i+1)if(d.u_gpu_ebul.b_act[i])n=n+1;
 if(n<1 || !d.u_card2.curve_active[0])$fatal(1,"scatter/curve missing count=%0d",n);
 for(i=0;i<30;i=i+1)begin tick;if(i%10==9)$display("step %d active=%h",i+1,d.u_card2.curve_active);end
 if($test$plusargs("contact"))begin
   if(misses!=1 || d.u_card2.curve_active!==0)$fatal(1,"MISS path");
   $display("PASS contact, observed MISS and cleared all curves");$finish;
 end
 else if(!d.u_card2.curve_active[1]||!d.u_card2.curve_active[2]||!d.u_card2.curve_active[3])$fatal(1,"missing curves");
 if(d.w_card2_render_busy)$fatal(1,"renderer deadline");
 force d.r_boss_phase=5;@(posedge clk);#1;if(d.w_card2_draw || d.w_card2_hit)$fatal(1,"phase clear");
 $display("PASS phase 4 top-level seed, boundary, scatter, four curves, shared renderer and exit");$finish;
end
initial begin #1000000000;$fatal(1,"timeout");end
endmodule
