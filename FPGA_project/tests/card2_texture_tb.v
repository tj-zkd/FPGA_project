`timescale 1ns/1ps
module card2_texture_tb;
reg clk=0, rst=0, frame=0;always #5 clk=~clk;
reg [9:0] sx=200, sy=200;
wire [4:0] index;wire [5:0] offset;wire draw,core,hit,busy;
curve_laser_shared_render d(.clk(clk),.reset_n(rst),.clear(1'b0),.frame_pulse(frame),.laser_index(index),.read_offset(offset),.selected_active(index==0),.selected_count(7'd1),.read_valid(1'b1),.read_x(20'sd12800),.read_y(20'sd12800),.scan_x(sx),.scan_y(sy),.player_x(10'd0),.player_fx(7'd0),.player_fy(7'd0),.player_y(10'd0),.player_invincible(1'b1),.draw(draw),.core(core),.hit(hit),.busy(busy));
task tickframe;begin @(negedge clk);frame=1;@(negedge clk);frame=0;end endtask
initial begin
 repeat(3) @(negedge clk);rst=1;wait(!busy);tickframe;wait(busy);wait(!busy);tickframe;repeat(3)@(negedge clk);
 if(!draw||!core)$fatal(1,"missing core %b %b",draw,core);
 sx=204;repeat(3)@(negedge clk);if(!draw||core)$fatal(1,"missing outer band %b %b",draw,core);
 sx=206;repeat(3)@(negedge clk);if(!draw)$fatal(1,"curve 14-unit visible width");
 sx=208;repeat(3)@(negedge clk);if(draw||core)$fatal(1,"outside");
 $display("PASS curve laser core, outer band and transparent region");$finish;
end
initial begin #5000000;$fatal(1,"timeout");end
endmodule
