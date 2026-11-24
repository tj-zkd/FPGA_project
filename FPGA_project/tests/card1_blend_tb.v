`timescale 1ns/1ps
module card1_blend_tb;
reg clk=0;always #5 clk=~clk;
touhou_core d(.pixel_clk(clk),.reset_n(1'b0),.scan_x(10'd0),.scan_y(10'd0),.scan_en(1'b0),.scan_vs(1'b0),.i_btn_up(1'b0),.i_btn_down(1'b0),.i_btn_left(1'b0),.i_btn_right(1'b0),.i_btn_start(1'b0),.vga_data_pin());
integer fg,bg,a,expected;
initial begin for(fg=0;fg<16;fg=fg+1)for(bg=0;bg<16;bg=bg+1)for(a=0;a<4;a=a+1)begin
expected=(fg*(a+1)+bg*(3-a))/4;if(d.card1_blend_channel(fg,bg,a)!==expected[3:0])$fatal(1,"blend f=%0d b=%0d alpha=%0d",fg,bg,a);end
$display("PASS 1024 RGB-channel alpha combinations");$finish;end
endmodule
