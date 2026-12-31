`timescale 1ns/1ps
module natural_test;
 reg clk=0,rst=0,enable=0,clear=0,frame=0,tw=0,inv=0;
 reg [12:0] ta=0;
 reg [31:0] lut[0:5424];
 reg [15:0] copy=0;
 reg [9:0] px=110,py=177;
 wire [7:0] new_map,old_map;
 always #5 clk=~clk;
`define PORTS .clk(clk),.reset_n(rst),.enable(enable),.frame_pulse(frame),.miss_clear(clear),.trig_wr(tw),.trig_addr(ta),.trig_value(lut[ta]),.copy_addr(copy),.hp_pixel(20'd0),.boss_x(10'd224),.boss_y(10'd80),.player_x(px),.player_y(py),.player_fx(7'b0),.player_fy(7'b0),.scan_x(10'b0),.scan_y(10'b0),.player_invincible(inv),.aim_x(17'd0),.aim_y(17'd16384)
 old_card2 #(.DDR_VIDEO(1)) o(.laser_copy(old_map),`PORTS);
 boss_card2_engine #(.DDR_VIDEO(1)) d(.laser_copy(new_map),`PORTS);
 integer t,e,i,q,checks=0,points=0,addresses=0,lit=0,hits=0,peak=0,cycles=0;
 reg sample;
 reg [5:0] addr=0;
 wire [39:0] hist[0:23];
 wire [55:0] head[0:23];
 genvar a,b;
 generate for(a=0;a<6;a=a+1)begin:em
  for(b=0;b<4;b=b+1)begin:l
   assign hist[4*a+b]=o.g_curve_emitter[a].g_curve[b].u_curve.synchronous_history.history[addr];
   assign head[4*a+b]={o.g_curve_emitter[a].g_curve[b].u_curve.head_x,o.g_curve_emitter[a].g_curve[b].u_curve.head_y,o.g_curve_emitter[a].g_curve[b].u_curve.angle};
  end
 end endgenerate
 // Independent frame stimulus drives all six owners, including the two
 // currently disabled by the production spell scheduler.
 task owners(input integer n);
 integer j;
 begin
   o.emitter_active=63;d.emitter_active=63;
   for(j=0;j<6;j=j+1)begin
     o.emitter_age[j]=n;d.emitter_age[j]=n;
     o.emitter_x[j]=(100+30*j)*64;d.emitter_x[j]=(100+30*j)*64;
     o.emitter_y[j]=(200+10*j)*64;d.emitter_y[j]=(200+10*j)*64;
     o.emitter_side[j]=j%4;d.emitter_side[j]=j%4;
   end
 end endtask
 task compare_render;
 integer m,nonzero;
 begin
   cycles=0;nonzero=0;
   while(d.render_busy || o.render_busy)begin
     @(negedge clk);cycles=cycles+1;
     if({d.render_busy,d.curve_hit,d.curve_graze,d.hit}!=={o.render_busy,o.curve_hit,o.curve_graze,o.hit})$fatal(1,"events t=%d cycle=%d",t,cycles);
     if(cycles>420000)$fatal(1,"overrun");
   end
   if(cycles>peak)peak=cycles;
   if(d.curve_hit)hits=hits+1;
   for(m=0;m<43008;m=m+1)begin
     copy=m;@(negedge clk);
     if(new_map!==old_map || (^new_map)===1'bx)$fatal(1,"bitmap t=%d addr=%d",t,m);
     addresses=addresses+1;
     if(new_map!=0)begin lit=lit+1;nonzero=nonzero+1;end
   end
   $display("MAP t=%d slots=%h nonzero=%d hit=%d cycles_after_update=%d",t,d.curve_active,nonzero,d.curve_hit,cycles);
 end endtask
 initial begin
   $readmemh("tests/expected_trig.mem",lut);
   repeat(5)@(negedge clk);rst=1;tw=1;
   for(i=4096;i<5120;i=i+1)begin ta=i;@(negedge clk);end
   tw=0;enable=1;
   repeat(43015)@(negedge clk);
   for(t=0;t<900;t=t+1)begin
     sample=t==225 || t==479 || t==650;
     frame=1;@(negedge clk);frame=0;
     if(!sample)begin o.frame_delay=0;d.frame_delay=0;end
     repeat(97)@(negedge clk);
     if(d.curves.state!==0 || o.curve_active!==d.curve_active || o.scatter_valid!==d.scatter_valid)
         $fatal(1,"status t=%d",t);
     for(i=0;i<24;i=i+1)if(o.curve_active[i])begin
       checks=checks+1;
       if(head[i]!==d.curves.heads[i] || (^head[i])===1'bx)$fatal(1,"head t=%d id=%d",t,i);
       addr=d.curves.age[i];#1;
       if(hist[i]!==d.curves.history[i*64+addr])$fatal(1,"history");
     end
     @(negedge clk);
     if(sample)compare_render();
   end
   if(checks<1000 || lit==0 || addresses!=129024)$fatal(1,"coverage");
   $display("PASS scheduler 900 frames heads=%d words=%d nonzero=%d",checks,addresses,lit);
   $finish;
 end
endmodule
