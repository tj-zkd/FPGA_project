`timescale 1ns/1ps
module card1_integration_tb;
reg clk=0,rst=0;always #5 clk=~clk;
touhou_core d(.pixel_clk(clk),.reset_n(rst),.scan_x(10'd0),.scan_y(10'd0),.scan_en(1'b0),.scan_vs(1'b0),.i_btn_up(1'b0),.i_btn_down(1'b0),.i_btn_left(1'b0),.i_btn_right(1'b0),.i_btn_start(1'b0),.vga_data_pin());
integer i,n;task tick;begin @(negedge clk);force d.w_frame_pulse=1;@(negedge clk);release d.w_frame_pulse;wait(!d.u_card1.busy);@(negedge clk);end endtask
initial begin #1;rst=0;#11;rst=1;force d.game_state=0;force d.r_boss_phase=2;force d.r_boss_hp=100;@(negedge clk);d.u_card1.wait_frames=0;tick;
n=0;for(i=0;i<512;i=i+1)if(d.u_card1.active[i])n=n+1;if(n!=96)$fatal(1,"phase2 expected 96 got %0d",n);
if(d.w_fire_en!==0)$fatal(1,"old stage2 still firing");
tick;if(!d.u_card1.valid)$fatal(1,"bitmap not displayed");force d.r_boss_hp=0;@(negedge clk);@(negedge clk);if(d.u_card1.active!=0||d.w_card1_draw||d.w_card1_hit)$fatal(1,"HP defeat cleanup");
$display("PASS first spell integrated, old pattern disabled, HP defeat cleanup");$finish;end
initial begin #10000000;$fatal(1,"timeout");end
endmodule
