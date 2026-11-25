`timescale 1ns/1ps
module black_ui_tb;
reg clk=0,rst=0;always #5 clk=~clk;reg [9:0] x=0,y=0;wire [11:0] rgb;
touhou_core d(.pixel_clk(clk),.reset_n(rst),.scan_x(x),.scan_y(y),.scan_en(1'b1),.scan_vs(1'b0),.i_btn_up(1'b0),.i_btn_down(1'b0),.i_btn_left(1'b0),.i_btn_right(1'b0),.i_btn_start(1'b0),.i_btn_slow(1'b0),.vga_data_pin(rgb));
task pixel(input integer xx,yy,input [11:0] expected);begin x=xx;y=yy;repeat(8)@(negedge clk);if(rgb!==expected)$fatal(1,"pixel %0d,%0d got %h expected %h",xx,yy,rgb,expected);end endtask
task panel_pixel(input integer xx,yy);begin x=xx;y=yy;repeat(8)@(negedge clk);if(rgb!==d.w_ui_pixel_rgb || rgb===12'h111)$fatal(1,"panel %0d,%0d got %h expected original texture %h",xx,yy,rgb,d.w_ui_pixel_rgb);end endtask
initial begin repeat(5)@(negedge clk);rst=1;force d.game_state=0;force d.r_score_bcd=32'h12345678;force d.r_graze_bcd=32'h00000035;force d.r_lives=3;force d.r_boss_hp=100;force d.r_boss_phase=2;force d.w_card1_draw=0;force d.w_card2_draw=0;force d.w_card7_draw=0;force d.w_ebul_draw=0;force d.w_pbul_draw=0;
 pixel(100,300,12'h000);panel_pixel(458,30);pixel(468,34,12'hfff);pixel(468,60,12'hfff);pixel(466,202,12'hfff);panel_pixel(470,204);
 $display("PASS black playfield, score label/digits and legible LIFE over original panel");$finish;end
endmodule
