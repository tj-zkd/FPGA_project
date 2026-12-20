`timescale 1ns/1ps
module hdmi_tb;
 reg pixel=0,serial=0,rst=0,de=0,hs=1,vs=1;
 always #10 pixel=~pixel;
 always #2 serial=~serial;
 wire [2:0] data;wire tc;
 junko_av d(.pcm_in(32'hfedc1234),.pixel(pixel),.serial(serial),.reset_n(rst),.de(de),.hs(hs),.vs(vs),
 .rgb(de?24'h123456:24'd0),.data(data),.tclk(tc));
 integer x,y,n,samples=0,acr=0,audio=0,info=0,avi=0,video=0,nonzero=0;
 wire [23:0] header=d.tx.true_hdmi_output.header;
 wire [55:0] sub=d.tx.true_hdmi_output.sub[0];
 always @(negedge pixel)if(!d.reset)begin
  if(d.sample_ce)samples=samples+1;
  if(d.tx.mode==1)begin
    if(d.tx.video_data!==24'h123456)$fatal(1,"RGB out of phase");
    video=video+1;
  end
  if(d.tx.true_hdmi_output.data_island_period && d.tx.true_hdmi_output.packet_pixel_counter==0)begin
   case(header[7:0])
    1:begin
      acr=acr+1;
      if({sub[35:32],sub[47:40],sub[55:48]}!==20'd6144 || {sub[11:8],sub[23:16],sub[31:24]}!==20'd25200)$fatal(1,"N/CTS %h",sub);
    end
    2:begin
      audio=audio+1;
      if(header[11:8]!==15 || sub[47:0]!==48'hfedc00123400 || ^sub===1'bx)$fatal(1,"bad stereo %h",sub);
      if(sub[23:0]!=0)nonzero=nonzero+1;
    end
    8'h84:info=info+1;
    8'h82:avi=avi+1;
   endcase
  end
 end
 initial begin
  repeat(20)@(negedge pixel);rst=1;vs=0;repeat(10)@(negedge pixel);
  for(n=0;n<420000;n=n+1)begin
    x=n%800;y=n/800;de=x<640 && y<480;hs=!(x>=656 && x<752);vs=!(y>=490 && y<492);
    @(posedge pixel);
    if(d.cx!==x || d.cy!==y)$fatal(1,"counter alignment %d %d %d %d",x,y,d.cx,d.cy);
    @(negedge pixel);
  end
  #1;
  $display("pixels=%d samples=%d audio packets=%d nonzero=%d ACR=%d info=%d AVI=%d",video,samples,audio,nonzero,acr,info,avi);
  if(video!=307200 || samples!=800 || audio<198 || nonzero<120 || acr!=16 || info<1 || avi<1)$fatal(1,"HDMI packet count");
  $display("PASS HDMI video + 48k stereo PCM");$finish;
 end
endmodule
