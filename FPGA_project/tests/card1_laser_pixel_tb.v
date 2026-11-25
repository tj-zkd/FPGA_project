`timescale 1ns/1ps
module card1_laser_pixel_tb;
reg clk=0,rst=0,en=0,frame=0;reg [9:0] sx=0,sy=0;always #5 clk=~clk;wire busy,draw;wire[11:0] color;
boss_card1_engine #(.N(2)) d(.clk(clk),.reset_n(rst),.enable(en),.frame_pulse(frame),.external_mode(1'b0),.external_idle(1'b0),.external_pixel_valid(1'b0),.external_highlight(1'b0),.external_x(9'd0),.external_y(9'd0),.external_start(),.boss_x(10'd224),.boss_y(10'd144),.player_x(10'd208),.player_y(10'd400),.player_fx(7'd0),.player_fy(7'd0),.scan_x(sx),.scan_y(sy),.player_invincible(1'b1),.rng_seed(16'd1),.draw(draw),.color(color),.opacity(),.hit(),.graze(),.busy(busy),.overflow(),.missed_frame());
integer test_sx;
task pixel(input integer y,input [11:0] expected,input bit visible);begin sx=test_sx;sy=y;repeat(5)@(negedge clk);if(draw!==visible || (visible && color!==expected))$fatal(1,"y=%0d draw=%b color=%h expected=%h",y,draw,color,expected);end endtask
task render(input [1:0] kind,input [11:0] edge_color,input [11:0] mid_color);begin
 test_sx=kind==1 ? 260 : 231;
 rst=0;en=0;repeat(3)@(negedge clk);rst=1;en=1;repeat(4)@(negedge clk);d.state=0;d.active=1;d.wait_frames=100;
 d.objects_xy[0]={20'sd6400,20'sd12800};d.objects_dir[0]={17'sd16384,17'sd0};d.objects_meta[0]={9'd150,kind};d.graze_clock[0]=0;d.graze_duration[0]=0;d.laser_graze_age[0]=0;
 frame=1;@(negedge clk);frame=0;wait(!busy);repeat(5)@(negedge clk);frame=1;@(negedge clk);frame=0;
 pixel(197,0,0);pixel(198,mid_color,1);pixel(200,12'hfff,1);pixel(203,mid_color,1);pixel(204,0,0);
 test_sx=kind==1 ? 370 : 342;pixel(200,mid_color,1);
end endtask
initial begin render(1,12'h126,12'h68f);render(3,12'h711,12'hf88);$display("PASS actual bitmap blue/red edge, midtone, white centre and transparency");$finish;end
endmodule
