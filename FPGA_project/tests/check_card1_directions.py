#!/usr/bin/env python3
"""Check paired ring directions against ideal circular formation."""
import math
import pathlib
import subprocess
import tempfile
root = pathlib.Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory(prefix='card1-directions-') as temp:
    executable = pathlib.Path(temp) / 'simulation'
    sources = root / 'FPGA_project.srcs/sources_1/new'
    subprocess.run(['iverilog','-g2012','-s','card1_directions_tb','-o',str(executable),
                    str(root/'tests/card1_directions_tb.v'),str(sources/'boss_card1_engine.v'),
                    str(sources/'boss_card7_engine.v')],check=True)
    text=subprocess.run(['vvp',str(executable)],cwd=root,check=True,capture_output=True,text=True).stdout
    base=None; errors=[]
    for line in text.splitlines():
        fields=line.split()
        if fields[0]=='BASE':base=int(fields[1])
        if fields[0]=='DIRECTION':
            i,x,y=map(int,fields[1:]);angle=2*math.pi*(base/4096+(i//2+(0.5 if i%2 else 0))/48)
            errors.append(math.hypot(x/16384-math.cos(angle),y/16384-math.sin(angle)))
    assert len(errors)==96 and max(errors)<0.0016,(len(errors),max(errors,default=0))
    print(f'PASS 96 bullet and laser directions; maximum unit-vector error {max(errors):.6f}')
