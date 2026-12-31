`timescale 1ns/1ps
module junko_sound(input clk,rstn,enable,ce,pause,input [5:0] events,output reg [31:0] pcm,
 input [31:0] ta,input tv,output tack,trv,input trdy,
 output [31:0] addr,output valid,input ack,input [63:0] data,input rv,last,input [1:0] resp,output ready);
 // HP0 uses 16 beats of 64 bits. Reserve the bus through RLAST.
 reg [2:0] state;
 localparam IDLE=0,TA=1,TR=2,AA=3,AR=4,SA=5,SR=6;
 wire [3:0] need;
 wire [9:0] next_block[0:3];
 reg [1:0] owner;
 reg [9:0] sblock;
 reg discard;
 wire [1:0] pick=need[0]?0:need[1]?1:need[2]?2:3;
 wire advance=ce && !pause;
 reg [5:0] pending;
 wire [3:0] restart=pending[5:2] & {4{advance}};
 wire [3:0] filling=(state==SR && rv && !discard) ? (4'b1<<owner) : 0;
 reg [19:0] block_no,blocks;
 reg [3:0] beat;
 reg [63:0] fifo[0:31];
 reg [1:0] full;
 reg wr,rd;
 reg [4:0] pos;
 assign addr=state==SA ? {15'h0ff7,sblock,7'b0} : state==AA ? 32'h1b000000+{block_no,7'b0} : ta;
 assign valid=state==SA || state==AA || (state==TA && tv);
 assign tack=state==TA && ack;
 assign trv=state==TR && rv;
 assign ready=state==SR || state==AR || (state==TR && trdy);
 wire consume=ce && full[rd] && !pause;
 always @(posedge clk) begin
  if(!rstn) begin
   owner<=0;sblock<=0;discard<=0;state<=IDLE;block_no<=0;blocks<=0;beat<=0;full<=0;wr<=0;rd<=0;pos<=0;
  end else begin
   if(consume) begin
    pos<=pos+1'b1;
    if(pos==31)begin full[rd]<=0;rd<=~rd;end
   end
   // Never abort a burst on retrigger. Drain and discard its old payload.
   if((state==SA || state==SR) && restart[owner])discard<=1;
   case(state)
    IDLE:if(tv)state<=TA;else if(enable && !full[wr] && (block_no!=0 || blocks==0))state<=AA;
         else if(enable && |need && !restart[pick])begin
          owner<=pick;sblock<=next_block[pick];discard<=0;state<=SA;
         end
    SA:if(ack)begin beat<=0;state<=SR;end
    SR:if(rv)begin beat<=beat+1'b1;if(last)state<=IDLE;end
    TA:if(ack && tv)state<=TR;
    TR:if(rv && last && trdy)state<=IDLE;
    AA:if(ack)begin state<=AR;beat<=0;end
    AR:if(rv)begin
     if(block_no==0 && beat==0) blocks<=(!resp && data[31:0]>0 && data[31:0]<646144) ? data[19:0] : 20'hfffff;
     beat<=beat+1'b1;
     if(last)begin
      state<=IDLE;
      if(block_no==0)begin if(blocks!=20'hfffff)block_no<=1;end
      else begin
       full[wr]<=1;wr<=~wr;
       block_no<=block_no==blocks ? 1 : block_no+1'b1;
      end
     end
    end
    default:state<=IDLE;
   endcase
  end
 end
 always @(posedge clk)if(state==AR && rv)fifo[{wr,beat}]<=resp ? 0 : data;
 wire [63:0] pair=fifo[{rd,pos[4:1]}];
 wire [31:0] music=full[rd] ? (pos[0] ? pair[63:32] : pair[31:0]) : 0;
 reg [15:0] phase[0:1],life[0:1],noise;
 wire signed [17:0] shot=phase[0][15] ? 18'sd280 : -18'sd280;
 wire signed [17:0] hit=noise[0] ? 18'sd320 : -18'sd320;
 wire signed [17:0] miss,spell,boom;
 wire signed [17:0] volley;
 th11_voice #(.N(22062),.BASE(0)) voice0(clk,rstn,advance,restart[0],need[0],next_block[0],filling[0],beat,last,resp ? 64'd0 : data,miss);
 th11_voice #(.N(30514),.BASE(192)) voice1(clk,rstn,advance,restart[1],need[1],next_block[1],filling[1],beat,last,resp ? 64'd0 : data,spell);
 th11_voice #(.N(41750),.BASE(448)) voice2(clk,rstn,advance,restart[2],need[2],next_block[2],filling[2],beat,last,resp ? 64'd0 : data,boom);
 th11_voice #(.N(10925),.BASE(800)) voice3(clk,rstn,advance,restart[3],need[3],next_block[3],filling[3],beat,last,resp ? 64'd0 : data,volley);
 wire signed [17:0] fx=(life[0]!=0 ? shot : 18'sd0)+(life[1]!=0 ? hit : 18'sd0)+miss+spell+boom+(volley>>>2);
 function [15:0] clip(input signed [17:0] x);
 begin clip=x>32767 ? 16'h7fff : x< -32768 ? 16'h8000 : x[15:0];end
 endfunction
 integer i;
 always @(posedge clk)begin
  if(!rstn)begin
   pending<=0;pcm<=0;noise<=1;
   for(i=0;i<2;i=i+1)begin life[i]<=0;phase[i]<=0;end
  end else begin
   pending<=(ce && !pause ? 6'd0 : pending)|events;
   if(ce)begin
    pcm<=pause ? 0 : {clip($signed(music[31:16])+fx),clip($signed(music[15:0])+fx)};
    if(!pause)begin
     noise<={noise[14:0],noise[15]^noise[13]^noise[12]^noise[10]};
     phase[0]<=phase[0]+320+(life[0]>>1);
     for(i=0;i<2;i=i+1)if(life[i]!=0)life[i]<=life[i]-1'b1;
     if(pending[0])life[0]<=1550;
     if(pending[1])life[1]<=410;
    end
   end
  end
 end
endmodule

// Two 128-byte pages per voice, one playing while HP0 fills the other.
module th11_voice #(parameter N=1,BASE=0)(input clk,rstn,advance,start,
 output need,output [9:0] next_block,input filling,input [3:0] beat,
 input last,input [63:0] data,output signed [17:0] sample);
 (* ram_style="distributed" *) reg [63:0] pages[0:31];
 reg [1:0] full;
 reg wr,rd,active;
 reg [8:0] fetched;
 reg [15:0] index;
 reg [1:0] sub;
 assign need=active && !full[wr] && fetched<(N+127)/128;
 assign next_block=BASE+fetched;
 wire [63:0] word64=pages[{rd,index[6:3]}];
 wire [7:0] q=word64[index[2:0]*8+:8];
 assign sample=active && full[rd] ? $signed({{4{q[7]}},q,6'b0}) : 18'sd0;
 always @(posedge clk)begin
  if(filling)pages[{wr,beat}]<=data;
  if(!rstn || start)begin
   active<=rstn;full<=0;wr<=0;rd<=0;index<=0;sub<=0;fetched<=0;
  end else begin
   if(filling && last)begin full[wr]<=1;wr<=~wr;fetched<=fetched+1'b1;end
   if(advance && active && full[rd])begin
    if(sub==2)begin
     sub<=0;
     if(index==N-1)active<=0;
     else begin
      index<=index+1'b1;
      if(index[6:0]==127)begin full[rd]<=0;rd<=~rd;end
     end
    end else sub<=sub+1'b1;
   end
  end
 end
endmodule
