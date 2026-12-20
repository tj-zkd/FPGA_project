`timescale 1ns/1ps
module junko_av(input wire [31:0] pcm_in,output wire sample_ce,input wire pixel,serial,reset_n,de,hs,vs,input wire [23:0] rgb,
                output wire [2:0] data,output wire tclk);
 // Align the internal VIC 1 raster to the first video pixel after VS.
 // All video sources, the VTC and this encoder share the same pixel clock.
 logic seen_vs=0,running=0;
 wire first=seen_vs && de && hs && vs;
 wire reset=!reset_n || !(running || first);
 logic [23:0] rgb_q;
 always_ff @(posedge pixel) begin
   rgb_q<=de ? rgb : 24'd0;
   if(!reset_n)begin running<=0;seen_vs<=0;end
   else begin
     if(!vs)seen_vs<=1;
     if(first)running<=1;
   end
 end
 // 25.2 MHz / 525 = 48 kHz. The adapted packet engine uses this as
 // a clock enable; no fabric-generated audio clock or CDC is required.
 logic [9:0] divider=0;
 assign sample_ce=!reset && divider==524;
 always_ff @(posedge pixel) divider<=reset || sample_ce ? 0 : divider+1'b1;
 wire [15:0] pcm[1:0];
 assign pcm[0]=pcm_in[15:0];
 assign pcm[1]=pcm_in[31:16];
 wire [9:0] cx,cy;
 hdmi #(.VIDEO_ID_CODE(1),.VIDEO_REFRESH_RATE(60.0),.AUDIO_RATE(48000),
        .AUDIO_BIT_WIDTH(16),.DVI_OUTPUT(0),.VENDOR_NAME("ALINX   "),
        .PRODUCT_DESCRIPTION("Junko AX7020    ")) tx(
   .clk_pixel(pixel),.clk_pixel_x5(serial),.clk_audio(sample_ce),.reset(reset),
   .rgb(rgb_q),.audio_sample_word(pcm),.tmds(data),.tmds_clock(tclk),.cx(cx),.cy(cy));
endmodule
