from types import SimpleNamespace
import keyboard_uart as k
class Fake:
 def __init__(self,*a,**kw): self.writes=[];self.closed=False
 def write(self,b):self.writes.append(b);return len(b)
 def close(self):self.closed=True
k.serial.Serial=Fake
root=k.tk.Tk();root.withdraw()
c=k.Controller(root);c.port.set('TEST');c.connect();link=c.link
for key in ['w','w','right']:c.press(SimpleNamespace(keysym=key))
c.tick();assert link.writes[-1]==k.packet(9)
c.release(SimpleNamespace(keysym='w'));c.tick();assert link.writes[-1]==k.packet(8)
root.focus_displayof=lambda: None
c.check_focus();c.tick();assert link.writes[-1]==k.packet(0)
c.press(SimpleNamespace(keysym='Return'));c.tick();assert link.writes[-1]==k.packet(16)
c.disconnect();assert link.writes[-1]==k.packet(0) and link.closed
root.destroy()
print('PASS: packet encoding, simultaneous keys, repeat, release, focus loss, start, disconnect')
