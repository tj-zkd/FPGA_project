`timescale 1ns/1ps
// One 2x2 cell = 12 bullet + 8 laser bits. Three cells per HP1 beat.
// Start reading scratch one clock BEFORE CLEAR overwrites each cell.
module hp_video(input clk,rstn,enable,frame,de,input [9:0] x,y,
 output [15:0] fetch,input [19:0] cells,output reg [19:0] pixel,
 output [31:0] awaddr,output reg awvalid,input awready,
 output [63:0] wdata,output reg wvalid,output wlast,input wready,
 input bvalid,input [1:0] bresp,
 output [31:0] araddr,output reg arvalid,input arready,
 input [63:0] rdata,input rvalid,rlast,input [1:0] rresp,
 output reg fault);
 reg reading;
 reg bank,live,copying,dvalid;
 reg [15:0] src;
 reg [1:0] pack_i;
 reg [39:0] hold;
 reg [9:0] put,get;
 (* ram_style="distributed" *) reg [63:0] fifo[0:511];
 reg [9:0] issued,acked;
 reg [3:0] beat;
 wire start=!reading && !arvalid && frame && enable && !copying && !dvalid && !awvalid && !wvalid && put==get && issued==acked;
 assign fetch=start ? 0 : src;
 wire push=dvalid && pack_i==2;
 assign wlast=beat==15;
 assign wdata=fifo[get[8:0]];
 assign awaddr={14'h07fa,bank,issued,7'd0};
 wire [9:0] level=put-get;
 wire overrun=push && level==512;
 reg bad;
 wire row_req=de && x==0 && y>=14 && y<=460 && !y[0] && live;
 wire [7:0] row=y[8:1]-7;
 reg [7:0] target;
 reg [5:0] dest;
 
 reg [1:0] valid;
 (* ram_style="distributed" *) reg [59:0] line[0:127];
 assign araddr={14'h07fa,bank,target,dest[5:4],7'd0};
 wire [9:0] rx=x-32;
 wire [6:0] col=rx/6;
 wire [2:0] part=rx-col*6;
 wire [59:0] group_data=line[{y[1],col[5:0]}];
 always @(posedge clk)begin
  if(push && !overrun)fifo[put[8:0]]<={4'b0,cells,hold};
  if(reading && rvalid)line[{target[0],dest}]<=rdata[59:0];
  pixel<=valid[y[1]] && !bad && x>=32 && x<416 && y>=16 && y<464 ?
   (part<2 ? group_data[19:0] : part<4 ? group_data[39:20] : group_data[59:40]) : 0;
  if(!rstn)begin
   bank<=0;live<=0;copying<=0;dvalid<=0;src<=0;pack_i<=0;put<=0;get<=0;
   issued<=0;acked<=0;beat<=0;awvalid<=0;wvalid<=0;bad<=0;fault<=0;
   arvalid<=0;reading<=0;valid<=0;dest<=0;target<=0;pixel<=0;
  end else begin
   dvalid<=start || copying;
   if(start)begin
    live<=1;bank<=~bank;src<=1;copying<=1;pack_i<=0;issued<=0;acked<=0;valid<=0;bad<=0;
   end else if(copying)begin
    if(src==43007)begin copying<=0;src<=0;end else src<=src+1'b1;
   end
   if(dvalid)begin
    hold<={cells,hold[39:20]};
    pack_i<=push ? 0 : pack_i+1'b1;
    if(push && !overrun)put<=put+1'b1;
   end
   if(!awvalid && !wvalid && level>=16 && issued-acked<8)begin awvalid<=1;wvalid<=1;end
   if(awvalid && awready)begin issued<=issued+1'b1;awvalid<=0;end
   if(wvalid && wready)begin
    get<=get+1'b1;beat<=beat+1'b1;
    if(wlast)wvalid<=0;
   end
   if(bvalid)acked<=acked+1'b1;
   if(row_req)begin
    valid[row[0]]<=0;
    if(!reading && !arvalid && acked>{row,2'b11})begin
     target<=row;dest<=0;arvalid<=1;
    end else begin fault<=1;bad<=1;end
   end
   if(arvalid && arready)begin arvalid<=0;reading<=1;end
   if(reading && rvalid)begin
    dest<=dest+1'b1;
    if(rlast)begin
     reading<=0;
     if(dest==63)valid[target[0]]<=1;else arvalid<=1;
    end
   end
   if(overrun)begin copying<=0;dvalid<=0;end
   // A full FIFO may contain a partial burst. Pad it with ignored data after overflow.
   if(bad && !copying && !dvalid && put[3:0]!=0 && level<512)begin
    put<=put+1'b1;
   end
   if(overrun || (rvalid && (|rresp || rlast!=(dest[3:0]==15))) ||
      (bvalid && |bresp) || (de && x==32 && y>=16 && y<464 && live && !valid[y[1]]))begin
    fault<=1;bad<=1;
   end
  end
 end
endmodule
