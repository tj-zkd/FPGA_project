`timescale 1ns/1ps
module sound_tb;
 reg clk=0,rstn=0,ce=0,pause=0,tv=0,ack=0,rv=0,last=0;
 reg [3:0] ev=0;
 reg [63:0] data=0;
 wire [31:0] addr,pcm;
 wire tack,trv,valid,ready;
 always #5 clk=~clk;
 junko_sound d(clk,rstn,1'b1,ce,pause,ev,pcm,32'h1ff00000,tv,tack,trv,1'b1,
  addr,valid,ack,data,rv,last,2'b0,ready);
 integer k,b=-1,v=0,i,j=0;
 reg [31:0] lo,hi;
 initial forever begin
  @(negedge clk);
  if(valid)begin
   repeat(3)@(negedge clk);
   if(addr==32'h1ff00000) begin v=v+1; end
   else begin
    b=b<2 ? b+1 : 1;
    if(addr!==32'h1b000000+128*b)$fatal(1,"address %h",addr);
   end
   ack=1;@(negedge clk);ack=0;
   for(k=0;k<16;k=k+1)begin
    repeat(k%3)@(negedge clk);
    lo=(b-1)*32+2*k+1;hi=lo+1;
    data=v>0 && tv ? 0 : b==0 ? 2 : {hi,lo};
    rv=1;last=k==15;
    #1;if(!ready || (trv!==(d.state==2)))$fatal(1,"response");
    @(negedge clk);rv=0;last=0;
   end
  end
 end
 initial begin
  repeat(5)@(negedge clk);rstn=1;
  repeat(17)@(negedge clk);tv=1;
  wait(tack);@(negedge clk);tv=0;
  repeat(250)@(negedge clk);
  for(i=0;i<180;i=i+1)begin
   pause=i>=31 && i<=42;ce=1;
   @(negedge clk);ce=0;
   if(pcm!==(pause ? 0 : j%64+1))$fatal(1,"PCM %d %h",i,pcm);
   if(!pause)j=j+1;
   repeat(10)@(negedge clk);
  end
  if(v!=1)$fatal(1,"texture");
  ev=15;@(negedge clk);ev=0;ce=1;
  repeat(2)@(negedge clk);
  if(pcm[31:16]===0 || ^pcm===1'bx)$fatal(1,"effects");
  $display("PASS DDR stereo loop, pause, texture arbitration and effects");$finish;
 end
 initial #100000 $fatal(1,"timeout");
endmodule
