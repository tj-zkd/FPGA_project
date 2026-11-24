#!/usr/bin/env python3
"""Compare ECL 412 steering against eight interpreter-generated cases."""
import math
import pathlib
import subprocess
import tempfile
root=pathlib.Path(__file__).resolve().parents[1]
sources=root/'FPGA_project.srcs/sources_1/new'
with tempfile.TemporaryDirectory(prefix='boss1-steering-') as temp:
    exe=pathlib.Path(temp)/'simulation'
    subprocess.run(['iverilog','-g2012','-s','steering_tb','-o',str(exe),
                    str(root/'tests/boss1_steering_tb.v'),str(sources/'boss1_motion.v'),
                    str(sources/'boss_card7_engine.v')],check=True)
    out=subprocess.run(['vvp',str(exe)],check=True,text=True,capture_output=True).stdout
    actual=[line.split() for line in out.splitlines() if len(line.split())==3]
    reference=[line.split() for line in (root/'tests/boss1_steering_reference.txt').read_text().splitlines()]
    assert len(actual)==len(reference)==8
    errors=[]
    for expected,observed in zip(reference,actual):
        assert expected[:2]==observed[:2],(expected,observed)
        error=((int(observed[2])/4096*2*math.pi-float(expected[2])+math.pi)%(2*math.pi))-math.pi
        errors.append(abs(error))
    assert max(errors)<0.004,max(errors)
    print(f'PASS 8 interpreter steering cases; maximum angular error {max(errors):.6f} rad')
