`timescale 1ns/1ps
// PS publishes {slow, heartbeat, start, right, left, down, up} atomically.
// Bundled-data transfer: mask is stable from before the synchronized toggle
// until the next host packet (nominally 20 ms); capture after an extra clock.
module ps_keyboard #(parameter TIMEOUT_CYCLES=11132813)(
 input clk,reset_n,input [6:0] ps_word,output reg [5:0] keys=0);
 (* ASYNC_REG="TRUE" *) reg [6:0] meta=0,sync=0;
 reg seen=0,pending=0;
 localparam AGE_WIDTH = TIMEOUT_CYCLES < 2 ? 1 : $clog2(TIMEOUT_CYCLES + 1);
 reg [AGE_WIDTH-1:0] age=0;
 always @(posedge clk) begin
  meta<=ps_word;sync<=meta;
  if(!reset_n) begin keys<=0;seen<=sync[5];pending<=0;age<=0;end
  else begin
   if(sync[5]!=seen) begin seen<=sync[5];pending<=1;end
   else if(pending) begin keys<={sync[6],sync[4:0]};pending<=0;age<=0;end
   else if(age<TIMEOUT_CYCLES) age<=age+1'b1;
   else keys<=0;
  end
 end
endmodule
