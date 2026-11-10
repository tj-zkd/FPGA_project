@echo off
call "E:\vivado\SDK\2019.1\bin\xsct.bat" "%~dp0run_keyboard.tcl"
if errorlevel 1 (
 echo Board start failed. Check JTAG connection and board power.
 pause
 exit /b 1
)
echo Board keyboard firmware started.
pause
