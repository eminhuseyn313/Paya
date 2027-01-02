#!/usr/bin/env python3
"""Snapshot comparison between two UI test runs (folders with shots/ inside, from the ui-test-shots branch).
For every screenshot with the same name it reports how much of the screen changed, and writes a side by side
picture (old | new | changed pixels in red) for each screen that moved more than the threshold.
Clocks, the status bar and animations always move a little, so the top 60 pt are ignored and 0.5% is noise.
Usage: compare.py <old run> <new run> [out folder]"""
import os, sys
from PIL import Image, ImageChops

old, new = sys.argv[1], sys.argv[2]
out = sys.argv[3] if len(sys.argv) > 3 else os.path.join(new, "diff")
os.makedirs(out, exist_ok=True)
a_dir, b_dir = os.path.join(old, "shots"), os.path.join(new, "shots")
a, b = set(os.listdir(a_dir)), set(os.listdir(b_dir))
rows = []
for name in sorted(a & b):
    x = Image.open(os.path.join(a_dir, name)).convert("RGB")
    y = Image.open(os.path.join(b_dir, name)).convert("RGB")
    if x.size != y.size:
        rows.append((100.0, name, "size changed")); continue
    top = int(x.size[1] * 0.06)   # status bar and clock
    box = (0, top, x.size[0], x.size[1])
    d = ImageChops.difference(x.crop(box), y.crop(box)).convert("L").point(lambda v: 255 if v > 24 else 0)
    changed = d.histogram()[255] / (d.size[0] * d.size[1]) * 100
    rows.append((changed, name, ""))
    if changed > 0.5:
        w, h = x.size
        side = Image.new("RGB", (w * 3, h), "white")
        side.paste(x, (0, 0)); side.paste(y, (w, 0))
        mark = y.copy(); red = Image.new("RGB", d.size, (255, 0, 0))
        mark.paste(red, (0, top), d); side.paste(mark, (w * 2, 0))
        side.thumbnail((1800, 1800)); side.save(os.path.join(out, "diff_" + name))
for pct, name, note in sorted(rows, reverse=True):
    flag = "CHANGED" if pct > 0.5 else "same"
    print(f"{flag:7} {pct:6.2f}%  {name} {note}")
for name in sorted(b - a):
    print(f"NEW              {name}")
for name in sorted(a - b):
    print(f"GONE             {name}")
