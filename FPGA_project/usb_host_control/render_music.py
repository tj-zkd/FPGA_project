from pathlib import Path
import argparse
import mido,numpy as np,tinysoundfont as ts,struct
parser=argparse.ArgumentParser(description='Render a GM MIDI to AX7020 stereo DDR blocks')
parser.add_argument('midi', type=Path)
parser.add_argument('sf2', type=Path)
parser.add_argument('output', type=Path)
args=parser.parse_args()
m=mido.MidiFile(str(args.midi))
if m.length*48000>=647168*32:
    parser.error('PCM exceeds the 79 MiB DDR allocation')
s=ts.Synth(samplerate=48000,gain=-12)
sf=s.sfload(str(args.sf2))
for c in range(16):s.program_select(c,sf,128 if c==9 else 0,0)
a=np.zeros((round(m.length*48000)+48000,2),np.float32)
t=i=0
for e in m:
 t+=e.time
 j=round(t*48000)
 if j>i:a[i:j]=np.frombuffer(s.generate_simple(j-i),'<f4').reshape(-1,2)
 i=j
 c=getattr(e,'channel',0)
 if e.type=='program_change':s.program_select(c,sf,128 if c==9 else 0,0 if c==9 else e.program)
 elif e.type=='note_on' and e.velocity:s.noteon(c,e.note,e.velocity)
 elif e.type in ('note_off','note_on'):s.noteoff(c,e.note)
 elif e.type=='pitchwheel':s.pitchbend(c,8192+e.pitch)
 elif e.type=='control_change' and e.control not in (0,32):s.control_change(c,e.control,e.value)
a=a[:i//32*32]
fade=min(48000,len(a)//4)
a[-fade:]*=np.linspace(1,0,fade)[:,None]
attack=min(240,len(a))
a[:attack]*=np.linspace(0,1,attack)[:,None]
assert np.isfinite(a).all() and np.std(a)>0
a*=17500/np.max(abs(a))
print(a.shape,np.std(a,axis=0))
with args.output.open('wb') as f:
 f.write(struct.pack('<I124x',len(a)//32))
 a.astype('<i2').tofile(f)
