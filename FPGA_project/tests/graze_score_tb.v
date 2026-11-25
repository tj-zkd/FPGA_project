`timescale 1ns/1ps
module graze_score_tb;
reg clk=0,rst=0;always #5 clk=~clk;
touhou_core d(.pixel_clk(clk),.reset_n(rst),.scan_x(10'd0),.scan_y(10'd0),.scan_en(1'b0),.scan_vs(1'b0),.i_btn_up(1'b0),.i_btn_down(1'b0),.i_btn_left(1'b0),.i_btn_right(1'b0),.i_btn_start(1'b0),.i_btn_slow(1'b0),.vga_data_pin());
initial begin
 repeat(3)@(negedge clk);rst=1;force d.game_state=0;force d.w_frame_pulse=0;force d.w_gpu_graze=0;force d.w_card1_graze=0;force d.w_card2_graze=0;force d.w_card7_graze=0;
 @(negedge clk);force d.w_card1_graze=1;@(negedge clk);force d.w_card1_graze=0;
 @(negedge clk);force d.w_card2_graze=1;@(negedge clk);force d.w_card2_graze=0;
 @(negedge clk);force d.w_card7_graze=1;@(negedge clk);force d.w_card7_graze=0;
 #1;if(d.r_graze_bcd!==32'h3 || d.r_score_bcd!==32'h1500)$fatal(1,"graze=%h score=%h",d.r_graze_bcd,d.r_score_bcd);
 $display("PASS graze events from spell engines counted outside frame pulse");$finish;
end
endmodule
