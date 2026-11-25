`timescale 1ns/1ps
module card1_scheduler_tb;
reg clk=0,rst=0,en=0,frame=0;always #5 clk=~clk;
boss_card1_engine #(.N(16)) d(.clk(clk),.reset_n(rst),.enable(en),.external_mode(1'b0),.external_idle(1'b0),.external_pixel_valid(1'b0),.external_highlight(1'b0),.external_x(9'd0),.external_y(9'd0),.frame_pulse(frame),.boss_x(10'd224),.boss_y(10'd80),.player_x(10'd208),.player_fx(7'd0),.player_fy(7'd0),.player_y(10'd400),.scan_x(10'd0),.scan_y(10'd0),.player_invincible(1'b1),.rng_seed(16'h1234),.draw(),.color(),.hit(),.busy(),.overflow(),.missed_frame());
integer f,count;reg [7:0] expected;
initial begin #1;rst=0;#11;rst=1;en=1;count=0;
for(f=0;f<1200;f=f+1)begin @(negedge clk);d.state=0;d.pending_count=0;frame=1;expected=0;
case(f)154,254,354,734,834,934:expected=96;574,584,594,1154,1164,1174,1184:expected=30;endcase
@(negedge clk);frame=0;if(d.pending_count!==expected)$fatal(1,"frame %0d got %0d expected %0d",f,d.pending_count,expected);if(expected)count=count+1;end
$display("PASS 1200-frame script schedule %0d waves",count);$finish;end
endmodule
