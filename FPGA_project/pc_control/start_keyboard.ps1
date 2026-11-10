$ErrorActionPreference = 'Stop'
python "$PSScriptRoot/keyboard_uart.py"
if ($LASTEXITCODE -ne 0) { throw 'Keyboard controller failed to start' }
