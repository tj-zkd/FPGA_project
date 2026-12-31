`timescale 1ns/1ps
module circle_test;
 reg clk=0,rst=0,en=0,frame=0,miss=0; reg [9:0] hp=200;
 wire busy,overflow,missed,draw,hit;
 wire start,done;wire [15:0] angle;wire [31:0] result;
 wire [17:0] ax,dsp_bx,ay,dsp_by;wire [47:0] cx,cy,xp,yp;
 always #5 clk=~clk;
 uart_ps_trig_0 trig(.aclk(clk),.aresetn(rst),.s_axis_phase_tvalid(start),.s_axis_phase_tdata(angle),.m_axis_dout_tvalid(done),.m_axis_dout_tdata(result));
 uart_ps_mac_x_0 mx(.CLK(clk),.A(ax),.B(dsp_bx),.C(cx),.P(xp));
 uart_ps_mac_y_0 my(.CLK(clk),.A(ay),.B(dsp_by),.C(cy),.P(yp));
 reg [9:0] sx=0,sy=0;
 touhou_core #(.DDR_VIDEO(1)) d(.rv_ready(1'b0),.rv_count(8'd0),.copy_addr(16'b0),.hp_pixel(20'b0),.pixel_clk(clk),.reset_n(rst),.textures_ready(1'b0),
 .rot_start(start),.rot_angle(angle),.rot_done(done),.rot_result(result),
 .mac_x_A(ax),.mac_x_B(dsp_bx),.mac_x_C(cx),.mac_x_P(xp),
 .mac_y_A(ay),.mac_y_B(dsp_by),.mac_y_C(cy),.mac_y_P(yp),
 .scan_x(sx),.scan_y(sy),.scan_en(1'b1),.scan_vs(1'b0),
 .i_btn_up(1'b0),.i_btn_down(1'b0),.i_btn_left(1'b0),.i_btn_right(1'b0),.i_btn_start(1'b0),.i_btn_slow(1'b0));

integer i,j,k,dx,dy,lim,px,py,hits=0,tests=0;
reg [2:0] phase;
reg [1:0] shape;
reg signed [19:0] bx,by;
reg signed [26:0] fx,fy;
reg expected;
initial begin
 repeat(8)@(negedge clk);rst=1;wait(d.trig_ready);repeat(4)@(negedge clk);
 force d.game_state=0;force d.r_boss_hp=300;
 force d.r_player_x=200;force d.r_player_y=160;
 force d.r_player_fx=7'd0;force d.r_player_fy=7'd0;
 for(j=0;j<4;j=j+1)begin
   phase=(j==0?3:j==1?2:6);shape=j==3?3:0;
   force d.r_boss_phase=phase; force d.u_card7.kind=shape;
   for(i=0;i<4096;i=i+1)begin
     dx=(i%64-32)*16;dy=(i/64-32)*16;
     bx=214*64+dx;by=183*64+dy;fx=bx*128;fy=by*128;
     force d.u_gpu_ebul.next_x=bx;force d.u_gpu_ebul.next_y=by;
     force d.u_card1.hit_center_x_q=bx;force d.u_card1.hit_center_y_q=by;
     force d.u_card7.draw_bx=fx;force d.u_card7.draw_by=fy;
     lim=j==3?984064:369664;expected=4*(dx*dx+dy*dy)<lim;
     #1;
     if(d.shared_hit!==expected ||
       d.u_card1.bullet_hit_q!==(j==1 && expected) ||
       d.u_card7.player_contact!==(j>=2 && expected) ||
       d.u_gpu_ebul.circle_hit!==(j==0 && expected))$fatal(1,"routing j=%d i=%d",j,i);
     tests=tests+1;
   end
 end
 force d.r_boss_phase=4;
 repeat(5)@(negedge clk);
 for(i=0;i<600;i=i+1)begin
   dx=(i%40-20)*64;dy=(i/40-7)*64;
   bx=214*64+dx;by=183*64+dy;
   @(negedge clk);
   d.u_card2.g_emitters[0].u_seed.x=bx+0;
   d.u_card2.g_emitters[0].u_seed.y=by;
   d.u_card2.g_emitters[1].u_seed.x=bx+16;
   d.u_card2.g_emitters[1].u_seed.y=by;
   d.u_card2.g_emitters[2].u_seed.x=bx+32;
   d.u_card2.g_emitters[2].u_seed.y=by;
   d.u_card2.g_emitters[3].u_seed.x=bx+48;
   d.u_card2.g_emitters[3].u_seed.y=by;
   d.u_card2.g_emitters[4].u_seed.x=bx+64;
   d.u_card2.g_emitters[4].u_seed.y=by;
   d.u_card2.g_emitters[5].u_seed.x=bx+80;
   d.u_card2.g_emitters[5].u_seed.y=by;

   repeat(6)@(negedge clk);
   for(k=0;k<6;k=k+1)begin
     px=dx+k*16;py=dy;
     expected=4*(px*px+py*py)<2663424;
     if(d.u_card2.seed_hit[k]!==expected)$fatal(1,"slot %d i %d",k,i);
     if(expected)hits=hits+1;
   end
 end
 $display("PASS circle routing=%d seed comparisons=3600 positives=%d",tests,hits);$finish;
end
initial begin #5000000;$fatal(1,"timeout");end
endmodule
