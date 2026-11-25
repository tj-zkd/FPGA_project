`timescale 1ns/1ps
module card7_engine_tb;
 reg clk=0,rst=0,en=0,frame=0; reg [9:0] hp=100; wire busy,overflow,missed,draw,hit;wire [11:0] color;
 always #5 clk=~clk;
 boss_card7_engine d(.clk(clk),.reset_n(rst),.enable(en),.frame_pulse(frame),.boss_x(10'd224),.boss_y(10'd80),.boss_hp(hp),.player_x(10'd208),.player_fx(7'd0),.player_fy(7'd0),.player_y(10'd400),.scan_x(10'd0),.scan_y(10'd0),.player_invincible(1'b1),.draw(draw),.color(color),.hit(hit),.busy(busy),.overflow(overflow),.missed_frame(missed));
 integer n,i,cycles;
 task tick; begin @(negedge clk);frame=1;@(negedge clk);frame=0;cycles=0;while(busy)begin @(negedge clk);cycles=cycles+1;if(cycles>1230000)$fatal(1,"exceeded 60 Hz budget");end end endtask
 task check(input integer expected);begin n=0;for(i=0;i<1024;i=i+1)if(d.active[i])n=n+1;if(n!=expected)$fatal(1,"expected %0d bullets got %0d",expected,n);end endtask
 initial begin #1;rst=0;#11;rst=1;en=1;@(negedge clk);d.age=93;tick;check(15);
 hp=76;tick;check(14);hp=48;tick;check(80);hp=16;tick;check(104);
 if(!d.enabled_layers[0]||!d.enabled_layers[1]||!d.enabled_layers[2]||overflow||missed)$fatal(1,"layer state or capacity fault");
 for(i=0;i<1024;i=i+1)begin d.active[i]=1;d.kind[i]=3;d.bx[i]=20'sd14336;d.by[i]=20'sd5120;d.vx[i]=0;d.vy[i]=0;d.bullet_age[i]=0;d.orientation[i]=0;end
 tick;if(overflow||missed)$fatal(1,"capacity fault");$display("PASS four overlapping layers, count 15/14/80/104 with transition clears, max workload %0d cycles",cycles);
 en=0;@(negedge clk);if(d.active!=0||draw||hit)$fatal(1,"phase exit did not clear");
 en=1;hp=100;@(negedge clk);d.age=1800;tick;if(d.enabled_layers[0])$fatal(1,"30 second threshold strictness");d.age=1801;tick;if(!d.enabled_layers[0] || d.enabled_layers[1] || d.enabled_layers[2])$fatal(1,"30 second trigger");
 d.age=3600;tick;if(d.enabled_layers[1])$fatal(1,"60 second threshold strictness");d.age=3601;tick;if(!d.enabled_layers[1])$fatal(1,"60 second trigger");
 d.age=5400;tick;if(d.enabled_layers[2])$fatal(1,"90 second threshold strictness");d.age=5401;tick;if(!d.enabled_layers[2])$fatal(1,"90 second trigger");
 $display("PASS 30/60/90 second triggers");$finish;end
endmodule
