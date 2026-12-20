@echo off
python "%~dp0usb_host_control\pack_textures.py" || exit /b 1
call "%~dp0usb_host_control\start_usb_keyboard.cmd"
exit /b %errorlevel%
