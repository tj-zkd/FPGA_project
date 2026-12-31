# HP1 display experiment

The existing design_file selects DDR_VIDEO=1. Unit tests can still select the
old renderer with DDR_VIDEO=0. Keep the new bitstream with its matching PS
initialization and loader. The music allocation now ends at 0x1fe80000 exclusive.
HP0 still serves textures, music and sound effects. Linux remains at 432 MiB.

HP1 uses 64-bit AXI3 INCR bursts with 16 beats at the pixel clock. Two 128 KiB
slots start at 0x1fe80000 and 0x1fea0000. Each uses 896 bursts (114688 bytes).
One 2x2 tile comprises four 3-bit bullet indices, four laser body bits and
four laser core bits. Three tiles fit in each beat, leaving four spare bits.

The PL keeps a single random-write scratch surface per layer. At the frame
boundary a synchronous read leads the next clear by one address. A 512-beat
FIFO absorbs temporary bus stalls. The front slot changes at the start of
copy, so this is a streaming design, not a whole-frame DDR commit. Before
requesting each row pair, the controller requires all four write responses
for it. Two pairs of lines alternate between prefetch and scanout. During
pause the scan repeats without writing. If a deadline is missed, the error
flag video_fault sticks until reset and the remaining overlay is suppressed
until another capture. This is a bounded-latency assumption, not a guarantee
under arbitrary DDR contention.

## Regression
- tests/run_hp.cmd tests two frame slots and pause using synthetic data.
- tests/run_hp_wave.cmd checks the captured 3-bit lanes against the write stream.
- tests/hp_sim/curve.cmd checks all laser body/core samples during clear.
- tests/hp_final/run.cmd captures four final spell frames using simulated AXI.
  Compare tests/hp_final/junko[1-4].hex with tests/junko[1-4].hex.
- For hardware testing use the matching launcher and monitor video_fault.
