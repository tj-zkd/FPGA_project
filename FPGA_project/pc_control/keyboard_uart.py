"""Focused-window UART keyboard controller. Protocol: A5, mask, mask XOR FF."""
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent / "vendor"))
import tkinter as tk
from tkinter import ttk, messagebox
import serial
from serial.tools import list_ports

BITS = {'w': 0, 'up': 0, 's': 1, 'down': 1, 'a': 2, 'left': 2,
        'd': 3, 'right': 3, 'return': 4, 'p': 4, 'shift_l': 5, 'shift_r': 5}

def packet(mask):
    return bytes((0xA5, mask & 63, (mask & 63) ^ 0xFF))

class Controller:
    def __init__(self, root):
        self.root, self.link, self.held = root, None, set()
        root.title('AX7020 UART Keyboard')
        root.geometry('540x280')
        self.port = tk.StringVar()
        self.status = tk.StringVar(value='Disconnected')
        self.ports = ttk.Combobox(root, textvariable=self.port, width=38)
        self.ports.pack(pady=12)
        ttk.Button(root, text='刷新串口', command=self.refresh).pack()
        ttk.Button(root, text='连接 / 断开', command=self.connect).pack(pady=8)
        ttk.Label(root, text='WASD / Arrows: move; Shift: slow\nEnter / P: start, pause, resume, restart\nKeep this window focused. Shooting is automatic.', justify='center').pack(pady=10)
        ttk.Label(root, textvariable=self.status).pack()
        root.bind('<KeyPress>', self.press)
        root.bind('<KeyRelease>', self.release)
        root.bind('<FocusOut>', self.blur)
        root.protocol('WM_DELETE_WINDOW', self.close)
        self.refresh()
        root.after(20, self.tick)

    def refresh(self):
        names = [p.device for p in list_ports.comports()]
        self.ports['values'] = names
        if names and self.port.get() not in names:
            self.port.set(names[0])

    def connect(self):
        if self.link:
            self.disconnect()
            return
        try:
            self.link = serial.Serial(self.port.get(), 115200, timeout=0, write_timeout=0.05)
            self.held.clear()
            self.link.write(packet(0))
            self.status.set('Connected: ' + self.port.get() + '  115200 8N1')
            self.root.focus_set()
        except (serial.SerialException, OSError) as exc:
            self.disconnect()
            messagebox.showerror('Serial connection', str(exc))

    def press(self, event):
        if event.keysym.lower() in BITS:
            self.held.add(event.keysym.lower())

    def release(self, event):
        self.held.discard(event.keysym.lower())

    def blur(self, event):
        # Ignore focus movement between widgets inside this application.
        self.root.after_idle(self.check_focus)

    def check_focus(self):
        if self.root.focus_displayof() is None:
            self.held.clear()

    def tick(self):
        if self.link:
            try:
                mask = 0
                for key in self.held:
                    mask |= 1 << BITS[key]
                self.link.write(packet(mask))
            except (serial.SerialException, OSError):
                self.disconnect()
                self.status.set('Connection lost')
        self.root.after(20, self.tick)

    def disconnect(self):
        self.held.clear()
        if self.link:
            try:
                self.link.write(packet(0))
            except (serial.SerialException, OSError):
                pass
            self.link.close()
            self.link = None
        self.status.set('Disconnected')

    def close(self):
        self.disconnect()
        self.root.destroy()

if __name__ == '__main__':
    root = tk.Tk()
    Controller(root)
    root.mainloop()
