$ErrorActionPreference = 'Stop'
$taskRoot = $PSScriptRoot
$compiler = 'E:/vivado/SDK/2019.1/gnu/aarch32/nt/gcc-arm-none-eabi/bin/arm-none-eabi-gcc.exe'
& $compiler -mcpu=cortex-a9 -marm -mfloat-abi=soft -O2 -Wall -Wextra -Werror -ffreestanding -fno-builtin -fno-unwind-tables -nostdlib "-I$taskRoot" "-T$taskRoot/linker.ld" "$taskRoot/start.S" "$taskRoot/main.c" -lgcc "-Wl,-Map=$taskRoot/keyboard.map" -o "$taskRoot/keyboard.elf"
if ($LASTEXITCODE -ne 0) { throw 'ARM firmware build failed' }
