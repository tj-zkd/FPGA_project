# AX7020 HDMI Touhou port

Based on the local FPGA-Touhou-Project technical document sections 5.1 and 5.2.
Source reference remains in ../FPGA-Touhou-Project-main/FPGA-Touhou-Project-main.

## Run
Program touhou_ax7020.bit using Vivado Hardware Manager.
HDMI output: 1920x1080p30. A 640x480 logical scene is doubled to 1280x960,
centered at HDMI position (320,60), with black surrounding pixels.

KEY1: up; KEY2: down; KEY3: left; KEY4: right. Buttons are active-low,
synchronized and debounced for approximately 5 ms.
Press KEY3 + KEY4 together, then release: start; during play pause/resume;
after win or loss restart. Shooting is automatic. Three lives.
No external keyboard, ARM software, DDR, or SD card is needed.

## Port details
The original six-stage boss, player/boss sprites, background palette,
64-enemy-bullet BRAM engine, collision, graze, scoring, lives and UI are retained.
EGo1-specific audio, volume ADC and seven-segment hardware are not connected.
The original CORDIC is replaced by a 1024-entry quantized angle ROM,
Q3.13-radian input and Q2.14 sin/cos output. This slightly quantizes direction.
Game logic runs at half pixel clock (~37.125 MHz), with eight-pixel HDMI control alignment.
All three clocks are phase-related MMCM outputs and crossing paths are timed.
Physics runs once per display frame (30 Hz rather than the original 60 Hz),
so animation, movement, cooldowns and invulnerability have twice the original
wall-clock duration. This build prioritizes the previously tested HDMI mode.

## Files
FPGA_project.srcs/sources_1/new/design_file.v: HDMI, buttons, scaling, alignment.
touhou_core.v: adapted original gameplay and sprite/UI renderer.
gpu_bullet_manager.v: original enemy bullet engine with declaration-order fix.
game_roms.v: two-cycle block ROMs for player, boss and 4-bit background.
angle_lut.v: sin/cos lookup ROM.
game_assets/*.mem: converted initialization data from original COE assets.
Memory paths are absolute for this workspace; regenerate or edit them if moved.
backup_hdmi_test/: preserved previous test design, constraints and build script.

## Build
Close the project, then source E:/FPGA/FPGA_project/FPGA_project/setup_game.tcl
in Vivado Tcl Console. The script opens and saves the project file references.
Output is touhou_ax7020.bit in the project root, not runs/impl_1/design_file.bit.
Do not use setup_hdmi.tcl to build the game; it is the older test script.

## Validation (2026-11-05)
Vivado 2019.1 synthesized, placed and routed the 64-bullet, half-pixel-clock version.
Final WNS 3.855 ns, WHS 0.121 ns; setup/hold failing endpoints: zero.
Bitstream generated successfully. DRC has warnings (DSP pipelining suggestions,
BRAM asynchronous-control/reset checks inherited from the engine, and no PS7),
but no DRC errors. Board reception and gameplay still require hardware testing.
Core simulation passed reset/start/movement/automatic shooting/pause/resume,
simulated damage/invulnerability, victory and restart. Damage/victory tests
inject events to test state transitions rather than proving all collision geometry.
Top-level simulation passed a complete 1080p active raster with known RGB pixels,
related-clock renderer operation and debounced board start/pause chord.
The TMDS and clock IPs are replaced with behavioral stubs in that top-level test;
physical serial encoding is checked by implementation, not that simulation.
A rendered logical frame is in tests/game_frame.png.

## UART keyboard version (2026-11-10)
The current RTL includes PS UART1 -> GPIO EMIO keyboard control.
Use uart_control/README_UART.md and setup_uart.tcl for this version.
Outputs are touhou_uart.bit plus uart_control/keyboard.elf; both must be loaded.
The earlier touhou_ax7020.bit remains a board-button-only build.

## Direct USB keyboard version (2026-11-10)
Current RTL now exports PS DDR for Linux USB HOST support.
Use setup_usb_host.tcl and usb_host_control/README_USB¼üÅÌ.md for this source version.
Direct keyboard boot uses touhou_usb_keyboard.bit plus the matching Linux boot package.
The prior UART and board-button bitstreams remain available as prebuilt versions.
