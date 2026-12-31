`timescale 1ns/1ps
module sound_tb;
 reg clk=0,rstn=0,ce=0,pause=0,tv=0,ack=0,rv=0,last=0;
 reg [5:0] ev=0;
 reg [63:0] data=0;
 wire [31:0] addr,pcm;
 wire tack,trv,valid,ready;
 always #5 clk=~clk;
 junko_sound d(clk,rstn,1'b1,ce,pause,ev,pcm,32'h1ff00000,tv,tack,trv,1'b1,
  addr,valid,ack,data,rv,last,2'b0,ready);
 integer len,fd,offset;
 reg silent=0;
 reg [7:0] image[0:131071];
 initial begin
  fd=$fopen("../../usb_host_control/junko_sfx.bin","rb");
  if($fread(image,fd)!=131072)$fatal(1,"pack");
  $fclose(fd);
 end
 integer k,b=-1,v=0,i,j=0;
 reg [31:0] lo,hi;
 initial forever begin
  @(negedge clk);
  if(valid)begin
   repeat(3)@(negedge clk);
   offset=-1;
   if(addr>=32'h1fee0000 && addr<32'h1ff00000)offset=addr-32'h1fee0000;
   else if(addr==32'h1ff00000) begin v=v+1; end
   else begin
    b=silent? -1:b; b=b<2 ? b+1 : 1;
    if(addr!==32'h1b000000+128*b)$fatal(1,"address %h",addr);
   end
   ack=1;@(negedge clk);ack=0;
   for(k=0;k<16;k=k+1)begin
    repeat(k%3)@(negedge clk);
    lo=(b-1)*32+2*k+1;hi=lo+1;
    data=v>0 && tv ? 0 : b==0 ? 2 : {hi,lo};
    if(silent)data=0;
    if(offset>=0)for(integer z=0;z<8;z++)data[z*8+:8]=image[offset+k*8+z];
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
  ce=0;wait(d.state==0);@(negedge clk);silent=1;rstn=0;repeat(4)@(negedge clk);rstn=1;
  for(j=2;j<=5;j=j+1)begin
   ev=1<<j;@(negedge clk);ev=0;
   ce=1;@(negedge clk);ce=0;
   repeat(100)@(negedge clk);
   len=j==2?22062:j==3?30514:j==4?41750:10925;
   fd=$fopen($sformatf("th11_%0d.txt",j),"w");
   for(i=0;i<len*3;i=i+1)begin
    @(negedge clk);ce=1;@(negedge clk);ce=0;
    if(^pcm===1'bx || pcm[31:16]!==pcm[15:0])$fatal(1,"channels");
    $fdisplay(fd,"%0d",$signed(pcm[15:0]));
   end
   $fclose(fd);
   @(negedge clk);ce=1;@(negedge clk);ce=0;if(pcm!==0)$fatal(1,"tail");
   $display("PASS voice %0d samples %0d",j,len);
  end
  ev=60;@(negedge clk);ev=0;ce=1;@(negedge clk);ce=0;
  wait(d.state==6 && d.owner==3 && d.beat==5);
  @(negedge clk);ev=32;@(negedge clk);ev=0;ce=1;@(negedge clk);ce=0;
  tv=1;wait(tack);@(negedge clk);tv=0;
  repeat(300)@(negedge clk);
  if(d.voice3.full!=3 || d.voice3.fetched!=2)$fatal(1,"stale restart");
  pause=1;ce=1;repeat(5)@(negedge clk);
  if(pcm!==0 || d.voice3.index!==0)$fatal(1,"pause");
  pause=0;ce=0;
  fd=$fopen("simultaneous.txt","w");
  for(i=0;i<4000;i=i+1)begin
   repeat(4)@(negedge clk);ce=1;@(negedge clk);ce=0;
   $fdisplay(fd,"%0d",$signed(pcm[15:0]));
  end
  $fclose(fd);
  $display("PASS concurrent voices, pause, texture request and in-flight restart");
  $display("PASS DDR stereo loop, pause, texture arbitration and effects");$finish;
 end
 initial #15000000 $fatal(1,"timeout");
endmodule
