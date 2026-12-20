`timescale 1ns/1ps
module card7_engine_tb;
 reg clk=0,rst=0,en=0,frame=0,miss=0; reg [9:0] hp=200;
 wire busy,overflow,missed,draw,hit;
 wire start,done;wire [15:0] angle;wire [31:0] result;
 wire [17:0] ax,bx,ay,by;wire [47:0] cx,cy,xp,yp;
 always #5 clk=~clk;
 uart_ps_trig_0 trig(.aclk(clk),.aresetn(rst),.s_axis_phase_tvalid(start),.s_axis_phase_tdata(angle),.m_axis_dout_tvalid(done),.m_axis_dout_tdata(result));
 uart_ps_mac_x_0 mx(.CLK(clk),.A(ax),.B(bx),.C(cx),.P(xp));
 uart_ps_mac_y_0 my(.CLK(clk),.A(ay),.B(by),.C(cy),.P(yp));
 boss_card7_engine d(.clk(clk),.reset_n(rst),.enable(en),.frame_pulse(frame),.miss_clear(miss),
 .rot_start(start),.rot_angle(angle),.rot_done(done),.rot_result(result),
 .mac_x_A(ax),.mac_x_B(bx),.mac_x_C(cx),.mac_x_P(xp),
 .mac_y_A(ay),.mac_y_B(by),.mac_y_C(cy),.mac_y_P(yp),
 .boss_x(10'd224),.boss_y(10'd80),.boss_hp(hp),.player_x(10'd208),.player_fx(7'd0),.player_fy(7'd0),.player_y(10'd400),
 .scan_x(10'd0),.scan_y(10'd0),.player_invincible(1'b1),.final_pixel(3'd1),
 .draw(draw),.hit(hit),.busy(busy),.overflow(overflow),.missed_frame(missed));
 integer n,i,cycles,launched=0;
 reg [1023:0] old;
 always @(negedge clk)if(d.spawn_write)begin
  if(launched==0 && (d.spawn_vx_q!==0 || d.spawn_vy_q!==16384))$fatal(1,"CORDIC mismatch %d %d",d.spawn_vx_q,d.spawn_vy_q);
  if($signed(xp)!==$signed(ax)*$signed(bx)+$signed(cx) || $signed(yp)!==$signed(ay)*$signed(by)+$signed(cy))$fatal(1,"DSP mismatch");
  launched=launched+1;
 end
 task tick(input integer health,input integer expected);begin
 hp=health;old=d.active;@(negedge clk);frame=1;@(negedge clk);frame=0;cycles=0;
 if((d.active & old)!==old)$fatal(1,"transition cleared bullets");
 while(busy)begin @(negedge clk);cycles=cycles+1;if(cycles>420000)$fatal(1,"exceeded frame budget");end
 n=0;for(i=0;i<1024;i=i+1)if(d.active[i])n=n+1;
 $display("hp=%d live=%d cycles=%d",hp,n,cycles);
 if(n!=expected||missed||overflow)$fatal(1,"bullet count or capacity");
 end endtask
 initial begin
 repeat(6)@(negedge clk);rst=1;en=1;@(negedge clk);d.age=5500;
 tick(200,15);tick(134,15);tick(133,29);tick(68,29);tick(67,109);tick(23,109);tick(22,133);
 miss=1;@(negedge clk);miss=0;
 if(d.active!==0 || draw || hit || d.enabled_layers!==7)$fatal(1,"miss did not preserve layers");
 for(i=0;i<1024;i=i+1)begin d.active[i]=1;d.bullet_store[i]={27'd1835008,27'd655360,18'd0,18'd0,8'd0,2'd3,3'd0};end
 tick(21,1024);$display("PASS final spell");$finish;
 end
endmodule
