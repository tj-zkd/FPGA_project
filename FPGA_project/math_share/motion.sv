`timescale 1ns/1ps
module motion_test;
reg clk=0,n=0,en=0,spell=0,p=0,go=0;
reg [9:0] player=200;
reg [15:0] seed=16'ha352;
wire [11:0] a,b,c;
wire [37:0] s1,s2,s3;
reg [31:0] cache;
reg [31:0] lut[0:5424];
always #5 clk=~clk;
always @(posedge clk)cache<=lut[a];
`define P .clk(clk),.reset_n(n),.frame_pulse(p),.initial_x(10'd185),.initial_y(10'd105),.player_x(player),.steer_value(cache)
ref_boss1 one(`P,.enable(en&&!spell),.steer_index(b),.x(s1[9:0]),.y(s1[19:10]),.moving(s1[20]),.direction_right(s1[21]),.rng_state(s1[37:22]));
ref_boss2 two(`P,.enable(en&&spell),.steer_index(c),.start_move(go),.seed(seed),.x(s2[9:0]),.y(s2[19:10]),.moving(s2[20]),.direction_right(s2[21]),.rng_state(s2[37:22]));
boss1_motion #(.DUAL(1)) m(`P,.enable(en),.steer_index(a),.spell_mode(spell),.spell_launch(go),.spell_seed(seed),.x(s3[9:0]),.y(s3[19:10]),.moving(s3[20]),.direction_right(s3[21]),.rng_state(s3[37:22]));
integer i,j,k,total=0,steps=0;
always @(negedge clk)if(n && en)begin
 if(s3!==(spell?s2:s1) || a!==(spell?c:b) || (^s3)===1'bx ||
   m.pos_x!==(spell?two.pos_x:one.pos_x) || m.pos_y!==(spell?two.pos_y:one.pos_y))
   $fatal(1,"motion mode=%d frame=%d new=%h old=%h",spell,i,s3,spell?s2:s1);
 total=total+1;
end
initial begin
 $readmemh("tests/expected_trig.mem",lut);
 repeat(6)@(negedge clk);n=1;
 for(j=0;j<6;j=j+1)begin
   spell=j%2;seed=seed+16'h291b;
   repeat(32)@(negedge clk);en=1;
   for(i=0;i<740;i=i+1)begin
     player=40+(i*7)%340;go=(i%65==12);p=1;
     @(negedge clk);p=0;go=0;
     repeat(29)@(negedge clk);
     if(m.moving)steps=steps+1;
   end
   en=0;
 end
 if(steps<1000)$fatal(1,"coverage");
 $display("PASS Boss Q13, RNG, direction and steering: frames=4440 cycles=%d moving=%d",total,steps);$finish;
end
endmodule
