`timescale 1ns/1ps
// Local Harvard RV32I. Host address is the byte offset from 0x42000000.
// WB addresses count words. One outstanding request, registered ACK.
// At most one emission per intro tick: publish tag and payload in one store.
module rv_rules(
 input clk,rst_n, input [10:0] snapshot,input consume, input video_fault,
 input [15:0] ha,input [31:0] hw,input he,input [3:0] hwe,output [31:0] hr,
 output [7:0] count,output ready);
 reg hold,manual;
 wire reset=!rst_n || hold;
 wire [29:0] ia,da;
 wire ic,is,dc,ds,dwe;wire [31:0] wd;wire [3:0] sel;
 reg iack,dack;
 wire ir=ic&&is&&!iack&&!reset,dr=dc&&ds&&!dack&&!reset;
 (* ram_style="block" *) reg [31:0] code[0:8191];
 (* ram_style="block" *) reg [31:0] ram[0:4095];
 initial $readmemh("rv/rules.mem",code);
 reg [31:0] iq,dq,mm,host;
 reg [10:0] snap;
 reg [18:0] cmd;
 reg valid;reg [31:0] commits,misses,fires;
 reg [7:0] version;
 reg fault;
 wire host_write=he && &hwe;
 wire load=hold && he && !ha[15];
 reg load_q,mem_q;
 assign hr=load_q ? iq : host;
 wire [31:0] rd=mem_q ? dq : mm;
 assign ready=valid && cmd[18:8]==snapshot && !reset && !manual;
 assign count=cmd[7:0];
 wire [12:0] pc=hold ? ha[14:2] : ia[12:0];
 always @(posedge clk) begin
   if(load && &hwe) code[pc]<=hw;
   if(load || ir) iq<=code[pc];
   if(dr && da[29:12]==18'h2)begin
     dq<=ram[da[11:0]];
     if(dwe)begin
       if(sel[0])ram[da[11:0]][7:0]<=wd[7:0];
       if(sel[1])ram[da[11:0]][15:8]<=wd[15:8];
       if(sel[2])ram[da[11:0]][23:16]<=wd[23:16];
       if(sel[3])ram[da[11:0]][31:24]<=wd[31:24];
     end
   end
 end
 always @(posedge clk)begin
   if(!rst_n)begin hold<=0;manual<=0;fault<=0;end
   else begin
     if(host_write && ha==16'hf000 && hw[31:16]==16'h5256)begin
       hold<=hw[0];manual<=hw[1];
     end
     if(video_fault)fault<=1;
   end
   load_q<=load;
   if(he)case(ha)
     16'hf000:host<={16'h5256,3'b0,version,fault,ready,valid,manual,hold};
     16'hf004:host<={21'b0,snapshot};
     16'hf008:host<={13'b0,cmd};
     16'hf00c:host<=commits;
     16'hf010:host<=misses;
     16'hf014:host<=fires;
     default:host<=0;
   endcase
   snap<=snapshot;
   iack<=ir;dack<=dr;
   mem_q<=da[29:12]==18'h2;
   mm<=da==30'h4000 ? {21'b0,snap} : 0;
   if(reset)begin
     iack<=0;dack<=0;cmd<=0;valid<=0;commits<=0;misses<=0;fires<=0;version<=0;
   end else begin
     if(snap!=snapshot) valid<=0;
     if(dr && dwe && &sel)begin
       if(da==30'h4001 && wd[31:8]=={13'd0,snapshot} &&
          (wd[7:0]==0 || wd[7:0]==5 || wd[7:0]==20))begin
         cmd<=wd[18:0];valid<=1;commits<=commits+1;
       end
       if(da==30'h4002)version<=wd[7:0];
     end
     if(consume && !manual)begin
       if(!ready)misses<=misses+1;
       else if(count!=0)fires<=fires+1;
     end
   end
 end
 VexRiscv cpu(.clk(clk),.reset(reset),.externalResetVector(32'b0),
   .timerInterrupt(1'b0),.softwareInterrupt(1'b0),.externalInterruptArray(32'b0),
   .iBusWishbone_CYC(ic),.iBusWishbone_STB(is),.iBusWishbone_ACK(iack),
   .iBusWishbone_ADR(ia),.iBusWishbone_DAT_MISO(iq),.iBusWishbone_ERR(1'b0),
   .dBusWishbone_CYC(dc),.dBusWishbone_STB(ds),.dBusWishbone_ACK(dack),
   .dBusWishbone_ADR(da),.dBusWishbone_DAT_MISO(rd),.dBusWishbone_DAT_MOSI(wd),
   .dBusWishbone_SEL(sel),.dBusWishbone_WE(dwe),.dBusWishbone_ERR(1'b0));
endmodule
