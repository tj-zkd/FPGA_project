$ErrorActionPreference = 'Stop'
$compiler = 'E:/vivado/SDK/2019.1/gnu/aarch32/nt/gcc-arm-none-eabi/bin/arm-none-eabi-gcc.exe'
& $compiler -mcpu=cortex-a9 -marm -mfloat-abi=soft -nostdlib "-Wl,--build-id=none" "-T$PSScriptRoot/boot_linux.ld" "$PSScriptRoot/boot_linux.S" -o "$PSScriptRoot/boot_linux.elf"
if ($LASTEXITCODE -ne 0) { throw 'Linux boot stub build failed' }
