`timescale 1ns/1ps
module render_tb;
 reg clk=0;always #5 clk=~clk;
 reg rst=0,vs=0,start=0,en=0;
 reg [9:0] x=0,y=0;
 wire [11:0] rgb;
 touhou_core dut(.pixel_clk(clk),.reset_n(rst),.scan_x(x),.scan_y(y),.scan_en(en),.scan_vs(vs),.i_btn_up(1'b0),.i_btn_down(1'b0),.i_btn_left(1'b0),.i_btn_right(1'b0),.i_btn_start(start),.vga_data_pin(rgb));
 integer f,n;
 initial begin
 repeat(10) @(negedge clk);rst=1;repeat(220000) @(negedge clk);
 start=1;repeat(5) @(negedge clk);start=0;
 vs=1;repeat(5) @(negedge clk);vs=0;repeat(220000) @(negedge clk);
 f=$fopen("game_frame.hex","w");en=1;
 for(n=0;n<307204;n=n+1) begin
  if(n<307200)begin x=n%640;y=n/640;end else en=0;
  @(negedge clk);
  if(n>=3 && n<307203) $fdisplay(f,"%03h",rgb);
 end
 $fclose(f);$display("PASS: game frame rendered");$finish;
 end
endmodule
