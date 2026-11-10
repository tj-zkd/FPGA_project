$ErrorActionPreference = 'Stop'
$compiler = 'E:/vivado/SDK/2019.1/gnu/aarch32/nt/gcc-arm-linux-gnueabi/bin/arm-linux-gnueabihf-gcc.exe'
& $compiler -O2 -static -Wall -Wextra -Werror "$PSScriptRoot/usb_keyboard_bridge.c" -o "$PSScriptRoot/touhou-usb-keyboard" -lrt
if ($LASTEXITCODE -ne 0) { throw 'USB keyboard bridge compilation failed' }
