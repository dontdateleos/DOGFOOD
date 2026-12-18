#!/usr/bin/env python3
"""Measures the tab switches in a simulator recording of -PMTabDemo (native/App/TabDemo.swift).

usage: tab-switch-frames.py video.mp4 tabdemo.txt [strips-dir]

The recording is read at 60 frames a second, 130 x 281 grey (ffmpeg). The corner square turns
before each input and the input follows TabDemo.lead (0.12 s) later. For each step it prints:
  bar      ms from the input to the first frame the tab bar changes
  content  ms from the input to the first frame the page changes
  still    ms from the input until the page stops changing (the last changed frame in 1.6 s)
  dips     frames after the page has settled where it changes again (a replayed intro or fade)
Writes a strip per step (every second frame from 0.1 s before the input, 20 frames) to strips-dir.
"""
import subprocess, sys, os
import numpy as np

W, H, FPS, LEAD = 130, 281, 60, 0.12

def frames(path):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-vf", f"fps={FPS},scale={W}:{H},format=gray",
                          "-f", "rawvideo", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.uint8).reshape(-1, H, W).astype(np.int16)

def mark_frames(path):
    """The corner square's red channel per frame (44 pt square: 6 x 6 px at the middle of 130 px wide)."""
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-vf", f"fps={FPS},scale={W}:{H},crop=6:6:4:4,format=rgb24",
                          "-f", "rawvideo", "-"], capture_output=True, check=True).stdout
    a = np.frombuffer(raw, np.uint8).reshape(-1, 6, 6, 3)
    return a[..., 0].mean(axis=(1, 2))

def changed(a, b, y0, y1, level=24, share=0.002):
    d = np.abs(a[y0:y1] - b[y0:y1]) > level
    return d.mean() > share

def main():
    video, log = sys.argv[1], sys.argv[2]
    out = sys.argv[3] if len(sys.argv) > 3 else None
    steps = [l.rstrip("\n").split("\t") for l in open(log) if l.strip() and not l.startswith("#")]
    names, times = [x[0] for x in steps], [float(x[1]) for x in steps]
    f = frames(video)
    # The square: green or magenta, read from the red channel of its middle.
    m = mark_frames(video)
    flips = [i for i in range(1, len(m)) if (m[i] > 128) != (m[i - 1] > 128)]
    print(f"{len(f)} frames, {len(flips)} marks at {flips}, {len(names)} steps")
    # Each step to its mark by the app's own times (a mark can be missed): the pairing of a step
    # and a mark that puts the most other steps within 100 ms of a mark.
    best = (-1, None)
    for k0 in range(len(times)):
        for j0 in flips:
            want = [j0 + (times[k] - times[k0]) * FPS for k in range(len(times))]
            got = [min(flips, key=lambda j: abs(j - w)) for w in want]
            n = sum(1 for g, w in zip(got, want) if abs(g - w) <= 6)
            if n > best[0]: best = (n, [g if abs(g - w) <= 6 else None for g, w in zip(got, want)])
    marks = best[1] or []
    bar = (int(H * 778 / 844), H)
    page = (int(H * 60 / 844), int(H * 770 / 844))
    rows = []
    for k, m in enumerate(marks):
        if m is None:
            rows.append((names[k], None, None, None, None)); continue
        i0 = m + round(LEAD * FPS)
        base = f[i0 - 1]
        tb = next((i for i in range(i0, min(len(f), i0 + 60)) if changed(f[i], f[i - 1], *bar)), None)
        tc = next((i for i in range(i0, min(len(f), i0 + 60)) if changed(f[i], base, *page)), None)
        moving = [i for i in range(i0, min(len(f), i0 + int(1.6 * FPS))) if changed(f[i], f[i - 1], *page)]
        last = moving[-1] if moving else None
        # Settled: the first run of 4 still frames after the page first moved; changes after it are dips.
        dips, still = 0, 0
        settled = None
        for i in range((tc or i0) + 1, min(len(f), i0 + int(1.6 * FPS))):
            if changed(f[i], f[i - 1], *page): still = 0
            else:
                still += 1
                if still == 4 and settled is None: settled = i
        if settled is not None:
            dips = sum(1 for i in moving if i > settled)
        ms = lambda i: None if i is None else round((i - i0) * 1000 / FPS)
        rows.append((names[k], ms(tb), ms(tc), ms(last), dips))
        if out:
            os.makedirs(out, exist_ok=True)
            a = max(0, i0 - 6)
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", video, "-vf",
                            f"fps={FPS},select='between(n,{a},{a + 39})*not(mod(n-{a},2))',scale=150:-1,tile=10x2",
                            "-fps_mode", "passthrough", "-frames:v", "1", f"{out}/step{k + 1:02d}.png"], check=True)
    print(f"{'step':12} {'bar':>6} {'content':>8} {'still':>6} {'dips':>5}")
    for r in rows:
        print(f"{r[0]:12} " + " ".join(f"{'-' if v is None else v:>{w}}" for v, w in zip(r[1:], (6, 8, 6, 5))))

main()
