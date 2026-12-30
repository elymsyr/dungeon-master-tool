"""Fail if a looping soundpad file clicks or jumps at its loop point.

For every looping WAV the end is joined to the start, as the player does, and
the join is compared with the rest of the same file:
  step  - sample-to-sample jump at the join vs the 99.9th percentile elsewhere
  hf    - high-frequency (click) energy in the 6 ms around the join vs the
          99.5th percentile of all 6 ms windows
Also checks that all stems of one music state have the same length.

Usage: python check_loops.py <soundpad_dir>
"""
import sys
from pathlib import Path

import numpy as np
from scipy.signal import butter, sosfilt

from common import SR, load

W = 256


def measure(x):
    steps = np.abs(np.diff(x, axis=0)).max(axis=1)
    step = np.abs(x[0] - x[-1]).max() / max(np.percentile(steps, 99.9), 1e-9)
    joined = np.concatenate([x[-SR:], x, x[:SR]])
    hp = sosfilt(butter(4, 5000, 'highpass', fs=SR, output='sos'), joined, axis=0)[SR:]
    body = hp[:len(x)]
    windows = np.array([np.sqrt(np.mean(body[i:i + W] ** 2)) for i in range(W, len(body) - W, W // 2)])
    join = np.sqrt(np.mean(hp[len(x) - W // 2:len(x) + W // 2] ** 2))
    return step, join / max(np.percentile(windows, 99.5), 1e-9)


def main(root):
    root = Path(root)
    bad = 0
    lengths = {}
    for path in sorted(root.rglob('*.wav')):
        rel = path.relative_to(root)
        if rel.parts[0] in ('sfx', 'imported'):
            continue
        x = load(path)
        step, hf = measure(x)
        ok = step <= 1.0 and hf <= 1.0
        bad += not ok
        print(f'{"ok  " if ok else "FAIL"} {str(rel):45} {len(x):9d} smp  step {step:5.2f}  hf {hf:5.2f}')
        if rel.parts[0] != 'ambience':
            lengths.setdefault((rel.parts[0], path.stem.rsplit('_', 1)[0]), set()).add(len(x))
    for state, found in lengths.items():
        if len(found) > 1:
            bad += 1
            print('FAIL stem lengths differ', state, found)
    sys.exit(1 if bad else 0)


if __name__ == '__main__':
    main(sys.argv[1])
