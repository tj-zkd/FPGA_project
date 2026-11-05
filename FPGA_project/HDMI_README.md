# AX7020 HDMI dynamic color test

- Output: 1920 x 1080 progressive, approximately 30 Hz, RGB888, no audio.
- Pixel clock: approximately 74.25 MHz; serializer clock: 5x pixel clock.
- Timing: H 1920/88/44/148 = 2200; V 1080/4/5/36 = 1125; positive sync.
- A moving RGB gradient changes once per frame. No ARM software or DDR required.
- Connect a 1080p30-capable display to the board HDMI output, select its HDMI input,
  then use Vivado Hardware Manager to program hdmi_1080p30.bit.
- Source: FPGA_project.srcs/sources_1/new/design_file.v.
- Constraints and bundled RGB-to-TMDS IP are taken from ALINX's supplied
  AX7020 course_s1_fpga/13_hdmi_out example; original notices are preserved.
- Build in Vivado Tcl Console: source E:/FPGA/FPGA_project/FPGA_project/setup_hdmi.tcl
  (close this project first, because the script opens it).
- Build outputs: hdmi_1080p30.bit, hdmi_routed.dcp, hdmi_timing_summary.txt, hdmi_drc.txt.
- The former LED constraint template has been replaced. HDMI reference assigns
  sys_clk to U18; do not reuse the LED template's clock/reset mapping.
- Hardware display still requires testing on the actual board.

Text overlay build: hdmi_text_1080p30.bit. Shows HDMI TEST, requested output format, board name, and a wrapping hexadecimal frame counter. This is generated status text, not an EDID report of the display's native resolution. White border checks cropping. Timing-only simulation uses IP stubs; physical TMDS reception needs board testing.
