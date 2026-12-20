`timescale 1ns/1ps
module junko_sound(input clk,rstn,enable,ce,pause,input [3:0] events,output reg [31:0] pcm,
 input [31:0] ta,input tv,output tack,trv,input trdy,
 output [31:0] addr,output valid,input ack,input [63:0] data,input rv,last,input [1:0] resp,output ready);
 // HP0 uses 16 beats of 64 bits. Reserve the bus through RLAST.
 reg [2:0] state;
 localparam IDLE=0,TA=1,TR=2,AA=3,AR=4;
 reg [19:0] block_no,blocks;
 reg [3:0] beat;
 reg [63:0] fifo[0:31];
 reg [1:0] full;
 reg wr,rd;
 reg [4:0] pos;
 assign addr=state==AA ? 32'h1b000000+{block_no,7'b0} : ta;
 assign valid=state==AA || (state==TA && tv);
 assign tack=state==TA && ack;
 assign trv=state==TR && rv;
 assign ready=state==AR || (state==TR && trdy);
 wire consume=ce && full[rd] && !pause;
 always @(posedge clk) begin
  if(!rstn) begin
   state<=IDLE;block_no<=0;blocks<=0;beat<=0;full<=0;wr<=0;rd<=0;pos<=0;
  end else begin
   if(consume) begin
    pos<=pos+1'b1;
    if(pos==31)begin full[rd]<=0;rd<=~rd;end
   end
   case(state)
    IDLE:if(tv)state<=TA;else if(enable && !full[wr] && (block_no!=0 || blocks==0))state<=AA;
    TA:if(ack && tv)state<=TR;
    TR:if(rv && last && trdy)state<=IDLE;
    AA:if(ack)begin state<=AR;beat<=0;end
    AR:if(rv)begin
     if(block_no==0 && beat==0) blocks<=(!resp && data[31:0]>0 && data[31:0]<647168) ? data[19:0] : 20'hfffff;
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
 reg [3:0] pending;
 reg [15:0] phase[0:3],life[0:3],noise;
 wire signed [17:0] shot=phase[0][15] ? 18'sd280 : -18'sd280;
 wire signed [17:0] hit=noise[0] ? 18'sd320 : -18'sd320;
 wire signed [17:0] boom=noise[1] ? $signed({3'b0,life[2][15:3]}) : -$signed({3'b0,life[2][15:3]});
 wire signed [17:0] bell=phase[3][15] ? 18'sd740 : -18'sd740;
 wire signed [17:0] fx=(life[0]!=0 ? shot : 18'sd0)+(life[1]!=0 ? hit : 18'sd0)+boom+(life[3]!=0 ? bell : 18'sd0);
 function [15:0] clip(input signed [17:0] x);
 begin clip=x>32767 ? 16'h7fff : x< -32768 ? 16'h8000 : x[15:0];end
 endfunction
 integer i;
 always @(posedge clk)begin
  if(!rstn)begin
   pending<=0;pcm<=0;noise<=1;
   for(i=0;i<4;i=i+1)begin life[i]<=0;phase[i]<=0;end
  end else begin
   pending<=(ce ? 4'd0 : pending)|events;
   if(ce)begin
    pcm<=pause ? 0 : {clip($signed(music[31:16])+fx),clip($signed(music[15:0])+fx)};
    if(!pause)begin
     noise<={noise[14:0],noise[15]^noise[13]^noise[12]^noise[10]};
     phase[0]<=phase[0]+320+(life[0]>>1);
     phase[3]<=phase[3]+(life[3]>8500 ? 900 : 1350);
     for(i=0;i<4;i=i+1)if(life[i]!=0)life[i]<=life[i]-1'b1;
     if(pending[0])life[0]<=1550;
     if(pending[1])life[1]<=410;
     if(pending[2])life[2]<=22000;
     if(pending[3])life[3]<=16000;
    end
   end
  end
 end
endmodule
