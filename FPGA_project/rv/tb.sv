`timescale 1ns/1ps
module rules_tb;
 reg clk=0,rst_n=0,consume=0,he=0;
 reg [10:0] snapshot=0;
 reg [15:0] ha=0;
 reg [31:0] hw=0;
 reg [3:0] hwe=0;
 wire [31:0] hr;wire [7:0] count;wire ready;
 rv_rules dut(clk,rst_n,snapshot,consume,1'b0,ha,hw,he,hwe,hr,count,ready);
 always #5 clk=~clk;
 reg [31:0] alt[0:8191];
 integer a,t,m,n,k,worst=0,total=0;
 task write(input [15:0] addr,input [31:0] val);
 begin
 @(negedge clk);ha=addr;hw=val;he=1;hwe=15;
 @(negedge clk);he=0;hwe=0;
 end endtask
 task check(input integer second);
 begin
 for(a=0;a<4;a=a+1)for(t=0;t<60;t=t+1)begin
   @(negedge clk);snapshot={a[1:0],t[8:0]}; #1;
   n=0;
   if((t==20&&a[0])||(t==50&&a[1]))n=20;
   else if((a[0]&&(t==23||t==second))||(a==2&&(t==53||t==second+30)))n=5;
   k=0;
   while(ready!==1 && k<1000)begin @(negedge clk);k=k+1;end
   if(k>worst)worst=k;
   if(ready!==1 || count!==n[7:0])$fatal(1,"snap=%h k=%d n=%d count=%d pc=%h",snapshot,k,n,count,dut.ia);
   consume=1;@(negedge clk);consume=0;total=total+1;
   repeat(20)@(negedge clk);
 end
 if(dut.version!==second[7:0] || dut.misses!==0)$fatal(1,"version or misses");
 $display("PASS SECOND=%d checks=240 fires=%d worst=%d",second,dut.fires,worst);
 end endtask
 initial begin
 $readmemh("rv/alternate.mem",alt);
 repeat(10)@(negedge clk);rst_n=1;
 check(29);
 write('hf000,32'h52560001);
 for(m=0;m<8192;m=m+1)write(m*4,alt[m]);
 for(m=0;m<8192;m=m+1)begin
   @(negedge clk);ha=m*4;he=1;
   @(negedge clk);if(hr!==alt[m])$fatal(1,"readback");he=0;
 end
 write('hf000,32'h52560000);
 check(27);
 write('hf000,32'h52560002);
 if(ready!==0)$fatal(1,"fallback");
 $display("PASS RAM readback 8192 words, fallback and %d commands",total);
 $finish;
 end
endmodule

