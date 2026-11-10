import sys,time,subprocess
from pathlib import Path
base=Path(__file__).resolve().parent
sys.path.insert(0,str(base.parent/'pc_control/vendor'))
import serial
with serial.Serial('COM7',115200,timeout=0.2) as port, (base/'jtag_latest.log').open('wb') as output, (base/'serial_latest.log').open('wb') as log:
 proc=subprocess.Popen(['cmd.exe','/c','E:/vivado/SDK/2019.1/bin/xsct.bat',str(base/'start_usb_keyboard.tcl')],stdout=output,stderr=subprocess.STDOUT,creationflags=subprocess.CREATE_NO_WINDOW)
 start=time.monotonic();done=None
 while time.monotonic()-start<150:
  data=port.read(4096)
  if data:log.write(data);log.flush()
  if proc.poll() is not None:
   if done is None:done=time.monotonic()
   if time.monotonic()-done>35:break
 print('Loader status:',proc.poll())
print((base/'serial_latest.log').read_text(errors='replace')[-18000:])
