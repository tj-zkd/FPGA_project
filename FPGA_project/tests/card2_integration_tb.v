`timescale 1ns/1ps
// Exercises stage-4 connection with a forced near-boundary boss position.
module card2_integration_tb;
reg clk=0,rst=0; always #5 clk=~clk;
touhou_core d(.pixel_clk(clk),.reset_n(rst),.scan_x(10'd224),.scan_y(10'd450),.scan_en(1'b1),.scan_vs(1'b0),.i_btn_up(1'b0),.i_btn_down(1'b0),.i_btn_left(1'b0),.i_btn_right(1'b0),.i_btn_start(1'b0),.vga_data_pin());
task tick;begin
 @(negedge clk);force d.w_frame_pulse=1;@(negedge clk);release d.w_frame_pulse;
 repeat(8)@(negedge clk);wait(d.u_gpu_ebul.state==0 && !d.w_card2_render_busy);#1;
end endtask
integer i,n;
initial begin
 #1;rst=0;#12;rst=1;force d.game_state=0;force d.r_boss_phase=4;force d.r_boss_hp=100;force d.r_boss_x=196;force d.r_boss_y=413;force d.w_card2_aim_x=0;force d.w_card2_aim_y=16384;
 wait(d.u_gpu_ebul.state==0 && d.u_gpu_ebul.r_phase==4 && !d.w_card2_render_busy);
 @(negedge clk);d.u_card2.u_schedule.remaining=0;tick;
 if(!d.u_card2.seed_active[0])$fatal(1,"seed missing");
 tick;tick;tick;tick;if(!d.u_card2.emitter_active[0])$fatal(1,"boundary missing");
 tick;n=0;for(i=0;i<512;i=i+1)if(d.u_gpu_ebul.b_act[i])n=n+1;
 if(n<1 || !d.u_card2.curve_active[0])$fatal(1,"scatter/curve missing count=%0d",n);
 for(i=0;i<30;i=i+1)tick;
 if(!d.u_card2.curve_active[1]||!d.u_card2.curve_active[2]||!d.u_card2.curve_active[3])$fatal(1,"missing curves");
 if(d.w_card2_render_busy)$fatal(1,"renderer deadline");
 force d.r_boss_phase=5;@(posedge clk);#1;if(d.w_card2_draw || d.w_card2_hit)$fatal(1,"phase clear");
 $display("PASS phase 4 top-level seed, boundary, scatter, four curves, shared renderer and exit");$finish;
end
initial begin #1000000000;$fatal(1,"timeout");end
endmodule
