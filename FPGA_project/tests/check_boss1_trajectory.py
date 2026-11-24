#!/usr/bin/env python3
"""Compare a Verilog trajectory dump with the saved C++ interpreter samples."""
import gzip
import math
import pathlib
import subprocess
import tempfile

root = pathlib.Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory(prefix='boss1-trajectory-') as temp:
    executable = pathlib.Path(temp) / 'simulation'
    subprocess.run(['iverilog', '-g2012', '-s', 'boss1_all_tb', '-o', str(executable),
                    str(root / 'tests/boss1_trajectory_tb.v'),
                    str(root / 'FPGA_project.srcs/sources_1/new/gpu_bullet_manager.v')], check=True)
    result = subprocess.run(['vvp', str(executable)], check=True, capture_output=True, text=True)
    actual = [line.split() for line in result.stdout.splitlines() if line.startswith('SAMPLE ')]
    with gzip.open(root / 'tests/boss1_reference_170f.txt.gz', 'rt') as stream:
        expected = [line.split() for line in stream]
    assert len(actual) == len(expected) == 96 * 170, (len(actual), len(expected))
    maximum = (0.0, (0, 0))
    for ref, sample in zip(expected, actual):
        _, frame, index, x, y = sample
        assert (frame, index) == tuple(ref[:2])
        delta = math.hypot(float(ref[2]) - int(x)/64, float(ref[3]) - int(y)/64)
        maximum = max(maximum, (delta, (int(frame), int(index))))
    assert maximum[0] < 0.1, maximum
    print(f'PASS {len(actual)} interpreter samples; maximum error {maximum[0]:.4f} px at {maximum[1]}')
