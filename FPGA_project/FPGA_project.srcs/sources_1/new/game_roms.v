`timescale 1ns/1ps
module player_rom(input clka,input [13:0] addra,output reg [11:0] douta);
 (* rom_style="block" *) reg [11:0] memory [0:10303];
 reg [11:0] data;
 initial $readmemh("E:/FPGA/FPGA_project/FPGA_project/game_assets/player_rom.mem",memory);
 always @(posedge clka) begin data <= memory[addra]; douta<=data; end
endmodule
module boss_rom(input clka,input [14:0] addra,output reg [11:0] douta);
 (* rom_style="block" *) reg [11:0] memory [0:20719];
 reg [11:0] data;
 initial $readmemh("E:/FPGA/FPGA_project/FPGA_project/game_assets/boss_rom.mem",memory);
 always @(posedge clka) begin data <= memory[addra]; douta<=data; end
endmodule
module background_rom(input clka,input [15:0] addra,output reg [3:0] douta);
 (* rom_style="block" *) reg [3:0] memory [0:65535];
 reg [3:0] data;
 initial $readmemh("E:/FPGA/FPGA_project/FPGA_project/game_assets/background_rom.mem",memory);
 always @(posedge clka) begin data <= memory[addra]; douta<=data; end
endmodule

module ui_rom(input clka,input [14:0] addra,output reg [3:0] douta);
 (* rom_style="block" *) reg [3:0] memory [0:32767];
 reg [3:0] data;
 initial $readmemh("E:/FPGA/FPGA_project/FPGA_project/game_assets/ui_rom.mem",memory);
 always @(posedge clka) begin data <= memory[addra]; douta<=data; end
endmodule

// 64x64 boundary-trigger sprite, RGB444 with f0f transparency.
module card2_seed_rom(input clka, input [11:0] addra, output reg [11:0] douta);
 (* rom_style="block" *) reg [11:0] memory [0:4095];
 initial $readmemh("card2_seed_rom.mem",memory);
 always @(posedge clka) douta <= memory[addra];
endmodule
