`timescale 1ns/1ps
// One BD Sin/Cos IP. Populate the legacy phase grids at power-up;
// after the last response, the final spell owns the core without extra latency.
module junko_trig_service(input clk,reset_n,input final_req,input [15:0] final_angle,
 output rot_start,output [15:0] rot_angle,input rot_done,input [31:0] rot_result,
 output reg ready,output reg wr,output reg [12:0] addr,output reg [31:0] value,
 input [11:0] steer_index,output reg [31:0] steer_value);
 localparam TOTAL=5425;
 reg [12:0] issue,received;
 reg [3:0] warm;
 reg launch,return_valid;
 reg [13:0] phase;
 reg [7:0] trim;
 reg [31:0] raw;
 reg [12:0] returned;
 (* rom_style="block" *) reg [13:0] grid[0:1328];
 (* rom_style="block" *) reg [7:0] correction[0:5424];
 initial begin
  $readmemh("game_assets/trig_phase.mem",grid);
  $readmemh("game_assets/trig_trim.mem",correction);
 end
 // Signed scaled radians. 4096 turn positions, 1024 Q13 bins,
 // 96-way ring, 108-way fan, 100-way ring, 1-degree turn.
 assign rot_start=ready ? final_req : launch;
 assign rot_angle=ready ? final_angle : {{2{phase[13]}},phase};
 wire [15:0] x=raw[15:0]+{{12{trim[3]}},trim[3:0]};
 wire [15:0] y=raw[31:16]+{{12{trim[7]}},trim[7:4]};
 always @(posedge clk)begin
  if(!reset_n)begin
   ready<=0;issue<=0;received<=0;warm<=0;launch<=0;return_valid<=0;wr<=0;
  end else if(!ready)begin
   if(!(&warm)) warm<=warm+1'b1;
   launch<=(&warm) && issue<TOTAL;
   if((&warm) && issue<TOTAL)begin
    phase<=issue[12] ? grid[issue[11:0]] : {issue[11:0],2'b00};
    issue<=issue+1'b1;
   end
   return_valid<=rot_done && received<TOTAL;
   if(rot_done && received<TOTAL)begin
    raw<=rot_result;trim<=correction[received];returned<=received;
    received<=received+1'b1;
   end
   wr<=return_valid;addr<=returned;value<={y,x};
   if(wr && addr==TOTAL-1)ready<=1;
  end else wr<=0;
 end
 (* ram_style="block" *) reg [31:0] steering[0:4095];
 always @(posedge clk)begin
  if(wr && !addr[12]) steering[addr[11:0]]<=value;
  steer_value<=steering[steer_index];
 end
endmodule

// The old iterative unit asserted done 18 clocks after accepting start.
// Preserve its timing and signed Q14 outputs with one synchronous cache read.
module steering_client(input clk,reset_n,start,input [11:0] angle,
 output [11:0] index,input [31:0] cached,
 output done,output reg signed [17:0] cos_out,sin_out);
 reg [18:0] delay;
 assign index=start ? angle : 12'd0;
 assign done=delay[18];
 always @(posedge clk)begin
  if(!reset_n)delay<=0;
  else if(start)delay<=19'd1;
  else delay<={delay[17:0],1'b0};
  if(delay[0])begin cos_out<=$signed(cached[15:0]);sin_out<=$signed(cached[31:16]);end
 end
endmodule
