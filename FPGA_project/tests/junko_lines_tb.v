`timescale 1ns/1ps
module junko_lines_tb;
 reg clk=0,rst=0;always #5 clk=~clk;
 reg [9:0] x=0,y=0;
 wire [31:0] addr;
 wire av,rr;reg ar=0,rv=0,last=0;
 reg [63:0] data;
 reg [1:0] resp=0;
 reg [8:0] bx;reg [6:0] px,ux;
 wire [11:0] b,p;wire [3:0] u;
 junko_lines d(.clk(clk),.reset_n(rst),.ready(1'b1),.scan_en(x<640),.x(x),.y(y),
  .player_y(10'd12),.boss_y(10'd10),.moving(1'b1),.bx(bx),.px(px),.ux(ux),
  .boss_pixel(b),.player_pixel(p),.ui_pixel(u),.araddr(addr),.arvalid(av),.arready(ar),
  .rdata(data),.rvalid(rv),.rlast(last),.rresp(resp),.rready(rr));
 reg [15:0] ram[0:163839];
 integer n,i,idx,requests=0,f;
 initial begin
  f=$fopen("../usb_host_control/junko_textures.bin","rb");
  if(f==0)$fatal(1,"missing texture pack");
  for(n=0;n<163840;n=n+1) begin
   ram[n][7:0]=$fgetc(f);ram[n][15:8]=$fgetc(f);
  end
  $fclose(f);
  forever begin
   wait(av);repeat(5)@(negedge clk);ar=1;
   idx=(addr-32'h1ff00000)>>1;
   if(idx<0||idx+63>=163840||idx%64!=0)$fatal(1,"AXI address");
   @(negedge clk);ar=0;requests=requests+1;
   for(i=0;i<16;i=i+1)begin
    if(i%3==0)@(negedge clk);
    data={ram[idx+3],ram[idx+2],ram[idx+1],ram[idx]};
    idx=idx+4;rv=1;last=(i==15);resp=(y==40 && i==2)?2:0;
    @(negedge clk);rv=0;last=0;
   end
  end
 end
 integer j,k,pc,uc,bc;
 initial begin
  repeat(4)@(negedge clk);rst=1;
  for(j=15;j<58;j=j+1)begin
   y=j;
   for(k=0;k<800;k=k+1)begin
    x=k;px=k%112;bx=k%280;ux=k%128;
    @(negedge clk);
    if(j>15 && k>0 && k<640)begin
     bc=(j-10)*512+(k-1)%280;
     pc=65536+(j-12+46)*128+(k-1)%112;
     uc=98304+((j-16)/2)*128+(k-1)%128;
     if(j==41)begin if(b!==12'hf0f || p!==12'hf0f || u!==0)$fatal(1,"failed burst displayed");end
     else if(b!==ram[bc][11:0] || p!==ram[pc][11:0] || u!==ram[uc][3:0])$fatal(1,"mismatch at %d %d %h %h %h",k,j,b,p,u);
    end
   end
  end
  if(requests!=387)$fatal(1,"burst count");
  $display("PASS texture lines with backpressure, alternate banks, and fault recovery");$finish;
 end
endmodule
