`timescale 1ns/1ps
module card1_laser_raster_tb;
reg clk=0;always #5 clk=~clk;
boss_card1_engine #(.N(2)) d(.clk(clk),.reset_n(1'b1),.enable(1'b1),.frame_pulse(1'b0),.external_mode(1'b0),.external_idle(1'b0),.external_pixel_valid(1'b0),.external_highlight(1'b0),.external_x(9'd0),.external_y(9'd0),.external_start(),.boss_x(10'd0),.boss_y(10'd0),.player_x(10'd0),.player_y(10'd0),.player_fx(7'd0),.player_fy(7'd0),.scan_x(10'd0),.scan_y(10'd0),.player_invincible(1'b1),.rng_seed(16'd1),.draw(),.color(),.opacity(),.hit(),.graze(),.busy(),.overflow(),.missed_frame());
reg [1:0] pixels[0:172031];reg signed [16:0] dx,dy;integer a,i,j,lane,cx,cy,n,along_x,along_y;
initial begin
 force d.beam=1;force d.beam_tip=0;force d.xq=20'sd12800;force d.yq=20'sd12800;force d.lenq=14'd4096;force d.kind=1;force d.ux=dx;force d.uy=dy;
 for(a=0;a<8;a=a+1)begin
 case(a)
 0:begin dx=16384;dy=0;end 1:begin dx=11585;dy=11585;end 2:begin dx=0;dy=16384;end 3:begin dx=-11585;dy=11585;end
 4:begin dx=-16384;dy=0;end 5:begin dx=-11585;dy=-11585;end 6:begin dx=0;dy=-16384;end 7:begin dx=11585;dy=-11585;end
 endcase
 for(i=0;i<172032;i=i+1)pixels[i]=0;
 for(i=0;i<2048;i=i+1)begin d.stamp=i;#1;if(d.visible&&d.pixel_ok)begin
   cx=(d.px>>>1)*2;cy=(d.py>>>1)*2;
   for(lane=0;lane<4;lane=lane+1)if(d.bitmap_write_lanes[lane]) pixels[(cy+(lane>>1))*384+cx+(lane&1)]=1;
 end end
 for(i=0;i<64;i=i+1)begin along_x=168+((dx*i)>>>14);along_y=184+((dy*i)>>>14);if(!pixels[along_y*384+along_x])$fatal(1,"direction %0d gap at %0d",a,i);end
 end
 force d.kind=1;d.stamp=0;#1;if(d.visible)$fatal(1,"transparent margin");
 d.stamp=3;#1;if(d.visible)$fatal(1,"head must taper");
 d.stamp=14*16+3;#1;if(!d.visible)$fatal(1,"body should widen");
 d.stamp=63*16+3;#1;if(d.visible)$fatal(1,"tail must taper");
 d.stamp=14*16+3;#1;if(!d.visible||d.spell_palette_index!=1)$fatal(1,"blue edge");
 d.stamp=32*16+3;#1;if(!d.visible||d.spell_palette_index!=2)$fatal(1,"blue mid");
 d.stamp=32*16+5;#1;if(!d.visible||d.spell_palette_index!=3)$fatal(1,"blue core");
 force d.kind=3;d.stamp=14*16+3;#1;if(!d.visible||d.spell_palette_index!=4)$fatal(1,"red edge");
 d.stamp=32*16+3;#1;if(!d.visible||d.spell_palette_index!=5)$fatal(1,"red mid");
 d.stamp=32*16+5;#1;if(!d.visible||d.spell_palette_index!=6)$fatal(1,"red core");
 $display("PASS 8 beam angles, continuous centreline, three blue/red intensity levels");$finish;
end
endmodule
