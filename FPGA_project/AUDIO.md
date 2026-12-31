# Junko HDMI audio

Run start_junko.cmd for volatile JTAG loading. The existing PS Linux keyboard service starts from RAM. No SD card is involved. The USB heartbeat enables the HP0 texture and audio readers.

## Local playback

The loader looks for ../audio_tools/music.bin relative to the project root. With no file it clears the header for effects-only playback. Keep music, fonts and renders outside this project. To change tracks without synthesis, install mido 1.3.3, numpy and tinysoundfont 0.3.7, then run the following from the project root with your own GM-compatible inputs and an existing output directory.

```
python usb_host_control/render_music.py input.mid gm.sf2 ../audio_tools/music.bin
```

Playback repeats the complete file including its intro. The renderer fades the last second. It ignores vendor SysEx and bank selection. Game pause freezes the sample position. Shot and hit retain their PL generators. Four independent PCM voices
use local TH11 samples. The miss event plays se_pldead00, phase entry
2/4/6 plays se_cat00 and PLAY to VICTORY plays se_enep01 (including
timeout). Boss volleys use se_tan00 at quarter gain with a three-frame retrigger interval. Original WAVs stay in th11_sfx. Run python th11_sfx/convert.py
then python th11_sfx/pack.py to rebuild the 16 kHz signed mono PCM bank. The mixer holds each value
for three 48 kHz samples. No external sound files are needed at runtime.
After tests/run_sound.cmd, run python th11_sfx/check.py to compare all
four isolated outputs and export the HDMI sample previews.

## Memory and tests

Linux owns the first 432 MiB. At 0x1B000000 a 128-byte header begins with a little-endian uint32 number of payload blocks (1 to 643071). Each block has 32 interleaved signed 16-bit stereo frames at 48000 Hz, left first. The 128 KiB junko_sfx.bin at 0x1FEE0000 contains miss, spell, defeat and volley at 128-byte page offsets 0, 192, 448 and 800. The PL keeps two distributed RAM pages per voice. HP0 prioritizes texture requests, then music, then effects. A retrigger discards any outstanding old burst after draining it. Both startup paths must load this bank before enabling the game. Textures begin at 0x1FF00000. Keep the DTB from pack_textures.py together with this loader.

Run tests/run_sound.cmd and tests/run_hdmi.cmd with Vivado 2019.1. To rebuild the IP use pack_pcm.tcl before setup_usb_host.tcl. After boot run check_music.tcl, check_sfx.tcl, check_textures.tcl and check_heartbeat.tcl under XSCT from usb_host_control. The memory tests sample DDR, and do not measure the monitor output.
