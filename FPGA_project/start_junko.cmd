@echo off
call "%~dp0usb_host_control\start_usb_keyboard.cmd"
exit /b %errorlevel%
