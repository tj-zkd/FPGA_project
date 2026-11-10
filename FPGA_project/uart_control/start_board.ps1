$ErrorActionPreference = 'Stop'
& 'E:/vivado/SDK/2019.1/bin/xsct.bat' "$PSScriptRoot/run_keyboard.tcl"
if ($LASTEXITCODE -ne 0) { throw 'Board start failed; see output above' }
