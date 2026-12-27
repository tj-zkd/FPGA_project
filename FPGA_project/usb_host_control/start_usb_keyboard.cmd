@echo off
setlocal
python "%~dp0pack_textures.py" || exit /b 1
set "USB_BOOT_MARKER=%TEMP%\touhou_usb_boot_%RANDOM%_%RANDOM%.ok"
call "D:\Xilinx\SDK\2019.1\bin\xsct.bat" "%~dp0start_usb_keyboard.tcl" "%USB_BOOT_MARKER%"
if not exist "%USB_BOOT_MARKER%" goto failed
echo JTAG loading completed. Wait for Linux startup and USB keyboard enumeration.
pause
exit /b 0
:failed
echo Startup FAILED. Linux and keyboard service have NOT been confirmed started.
echo Keep this window open and share the error above.
pause
exit /b 1

