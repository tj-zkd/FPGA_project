`timescale 1ns/1ps
module ps_keyboard_tb;
 reg clk=0;always #5 clk=~clk;
 reg rst=0;reg [6:0] word=0;wire [5:0] keys;
 ps_keyboard #(.TIMEOUT_CYCLES(40)) dut(.clk(clk),.reset_n(rst),.ps_word(word),.keys(keys));
 task publish(input [5:0] mask);
 begin @(negedge clk);word={mask[5],~word[5],mask[4:0]};repeat(7) @(negedge clk);end
 endtask
 initial begin
 repeat(5) @(negedge clk);rst=1;
 publish(9);if(keys!=9)$fatal(1,"diagonal movement");
 repeat(20) @(negedge clk);publish(9);
 repeat(25) @(negedge clk);if(keys!=9)$fatal(1,"heartbeat refresh");
 repeat(25) @(negedge clk);if(keys!=0)$fatal(1,"timeout release");
 publish(32);if(keys!=32)$fatal(1,"slow");
 publish(16);if(keys!=16)$fatal(1,"start");
 publish(0);if(keys!=0)$fatal(1,"explicit release");
 publish(1);rst=0;repeat(4) @(negedge clk);if(keys!=0)$fatal(1,"reset");
 rst=1;repeat(5) @(negedge clk);if(keys!=0)$fatal(1,"stale word after reset");
 publish(2);if(keys!=2)$fatal(1,"reconnect");
 $display("PASS: coherent mask, heartbeat, timeout, release, reset, reconnect");$finish;
 end
endmodule
