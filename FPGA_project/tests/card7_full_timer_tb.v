`timescale 1ns/1ps
module card7_full_timer_tb;
reg clk=0,rst=0,en=0,frame=0;always #5 clk=~clk;
boss_card7_engine d(.clk(clk),.reset_n(rst),.enable(en),.frame_pulse(frame),.boss_x(10'd224),.boss_y(10'd80),.boss_hp(10'd100),.player_x(10'd208),.player_fx(7'd0),.player_fy(7'd0),.player_y(10'd400),.scan_x(10'd0),.scan_y(10'd0),.player_invincible(1'b1),.draw(),.color(),.hit(),.busy(),.overflow(),.missed_frame());
integer f,c0=0,c1=0,c2=0,c3=0;reg [5:0] expected;
initial begin #1;rst=0;#11;rst=1;en=1;
 for(f=0;f<5940;f=f+1)begin
  @(negedge clk);d.state=1;frame=1;expected=0;
  if(f>=93 && ((f-93)%30)==0)begin expected[0]=1;c0=c0+1;end
  if(f>=1801 && ((f-1801)%40)==0)begin expected[2:1]=3;c1=c1+1;end
  if(f>=3601 && ((f-3601)%120)==0)begin expected[4:3]=3;c2=c2+1;end
  if(f>=5401 && ((f-5401)%10)==0)begin expected[5]=1;c3=c3+1;end
  @(negedge clk);frame=0;if(d.pending!==expected)$fatal(1,"frame %0d expected %b actual %b",f,expected,d.pending);
 end
 $display("PASS full 99s schedule: waves %0d %0d %0d %0d",c0,c1,c2,c3);$finish;
end
endmodule
