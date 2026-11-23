`timescale 1ns/1ps
module card7_integration_tb;
 reg clk=0,rst=0;always #5 clk=~clk;
 touhou_core d(.pixel_clk(clk),.reset_n(rst),.scan_x(10'd0),.scan_y(10'd0),.scan_en(1'b0),.scan_vs(1'b0),.i_btn_up(1'b0),.i_btn_down(1'b0),.i_btn_left(1'b0),.i_btn_right(1'b0),.i_btn_start(1'b0),.vga_data_pin());
 integer i,n;
 task tick;begin @(negedge clk);force d.w_frame_pulse=1;@(negedge clk);release d.w_frame_pulse;wait(!d.u_card7.busy);@(negedge clk);end endtask
 initial begin #1;rst=0;#11;rst=1;force d.game_state=0;force d.r_boss_phase=6;force d.r_boss_hp=100;@(negedge clk);d.u_card7.age=93;tick;
 n=0;for(i=0;i<1024;i=i+1)if(d.u_card7.active[i])n=n+1;if(n!=15)$fatal(1,"phase six did not spawn first ring: %0d",n);
 tick;if(!d.u_card7.valid)$fatal(1,"bitmap did not become visible");
 force d.r_boss_hp=0;@(negedge clk);@(negedge clk);if(d.u_card7.active!=0||d.w_card7_draw||d.w_card7_hit)$fatal(1,"phase end did not clear");
 $display("PASS phase six integration, visible buffer, and phase exit");$finish;end
 initial begin #20000000;$fatal(1,"timeout");end
endmodule
