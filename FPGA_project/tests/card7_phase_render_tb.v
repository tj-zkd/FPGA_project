`timescale 1ns/1ps
module card7_phase_render_tb;
reg clk=0,rst=0;always #5 clk=~clk;
touhou_core d(.pixel_clk(clk),.reset_n(rst),.scan_x(10'd0),.scan_y(10'd0),.scan_en(1'b0),.scan_vs(1'b0),.i_btn_up(1'b0),.i_btn_down(1'b0),.i_btn_left(1'b0),.i_btn_right(1'b0),.i_btn_start(1'b0),.i_btn_slow(1'b0),.vga_data_pin());
task tick;begin @(negedge clk);force d.w_frame_pulse=1;@(negedge clk);release d.w_frame_pulse;repeat(12)@(negedge clk);end endtask
task spell_tick;begin @(negedge clk);d.u_card7.state=1;d.u_card7.age=94;force d.w_frame_pulse=1;@(negedge clk);release d.w_frame_pulse;end endtask
initial begin
 repeat(3)@(negedge clk);rst=1;force d.game_state=0;force d.r_boss_phase=6;force d.r_boss_hp=100;force d.r_hit_flag=0;
 d.r_boss_x=196;d.r_boss_y=43;repeat(65)tick;
 if(d.r_boss_y!=107 || d.r_boss_x!=196)$fatal(1,"spell 3 entry");
 if(d.w_fire_en!==0)$fatal(1,"extraneous gpu bullets enabled");
 force d.r_boss_hp=1;spell_tick;if(d.u_card7.enabled_layers!==3'b001)$fatal(1,"first subphase");
 spell_tick;if(d.u_card7.enabled_layers!==3'b011)$fatal(1,"second subphase");
 spell_tick;if(d.u_card7.enabled_layers!==3'b111)$fatal(1,"third subphase");
 if(d.u_card7.CIRCLE_MASK==0 || d.u_card7.CIRCLE_BRIGHT==0 || d.u_card7.CIRCLE_MASK==d.u_card7.CIRCLE_BRIGHT)$fatal(1,"sprite masks");
 $display("PASS spell 3 position, no extra GPU emission, ordered subphases, sprite coverage");$finish;
end
initial begin #10000000;$fatal(1,"timeout");end
endmodule
