from pathlib import Path
root=Path(__file__).resolve().parent.parent
buf=bytearray(131072)
for name,page,n in [('pldead00',0,22062),('cat00',192,30514),('enep01',448,41750),('tan00',800,10925)]:
 data=bytes.fromhex((root/'game_assets'/('sfx_'+name+'.mem')).read_text())
 if len(data)!=n: raise ValueError(name)
 buf[page*128:page*128+n]=data
(root/'usb_host_control/junko_sfx.bin').write_bytes(buf)
