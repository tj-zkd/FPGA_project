AX7020 HDMI PCM IP, VIC 1 at 60 Hz, RGB888, stereo 48 kHz LPCM.
Adapted from https://github.com/hdl-util/hdmi at 517e21413d90affef34584c535e366be85a6b4cb under LICENSE-MIT.
Local changes include a 7-series serializer connection fix, pixel-domain
sample enable, synchronous ACR (N=6144, CTS=25200), external VTC alignment,
and a stereo PCM input with a sample enable output. Keep the VTC at 800x525
total and pixel/serializer clocks at 25.2/126 MHz.
