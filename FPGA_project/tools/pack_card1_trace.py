#!/usr/bin/env python3
"""Pack output from card1_trace_reference.cpp into the phase-one spell ROM.

The four input arrays correspond to large bullet, large laser, small bullet,
and small laser. Values are [x,y,length] from the C++ reference harness.
"""
import json
import math
import pathlib
import sys

if len(sys.argv) != 3:
    raise SystemExit('usage: pack_card1_trace.py reference.json card1_trace.mem')
trace = json.loads(pathlib.Path(sys.argv[1]).read_text())
if len(trace) != 4 or any(len(series) != 450 for series in trace):
    raise SystemExit('expected four 450-frame trajectories')
with pathlib.Path(sys.argv[2]).open('w') as out:
    for series in trace:
        tail_speed = math.hypot(*series[-1][:2]) - math.hypot(*series[-2][:2])
        for frame in range(512):
            x, y, length = series[min(frame, 449)]
            radial = math.hypot(x, y) + max(frame - 449, 0) * tail_speed
            out.write(f'{(round(radial * 64) << 14) | round(length * 64):08x}\n')
