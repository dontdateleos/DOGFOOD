#!/usr/bin/env python3
"""Figure contact sheets, web | native: docs/swift/screens/figures/compare-<page>-<theme>.png, and a
score per figure.

The web's pages come from tools/figures-web.mjs, the native ones from the screens job's log
(tools/screens-from-log.py). Both are 9 x 9 cells of 120 x 136 at 1x. The two renderers place
their dots on the same grid but antialias them differently, so each cell is blurred before it is
compared (the shape, tones and red must agree; single dot edges need not). A cell whose mean
difference is over the threshold is listed as differing.
Usage: python3 tools/figures-compare.py [threshold]
"""
import os, sys, json
from PIL import Image, ImageDraw, ImageFilter, ImageChops, ImageStat

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
DIR = os.path.join(ROOT, "docs", "swift", "screens", "figures")
COLS, ROWS, CELL, LABEL = 9, 9, 120, 16
TH = float(sys.argv[1]) if len(sys.argv) > 1 else 6.0
ids = json.load(open(os.path.join(ROOT, "spec", "figures.json")))["ids"]
DETAIL = ["back_squat", "deadlift", "kettlebell_swing", "lateral_raise", "pull_up", "sprint_acceleration", "landmine_rotation", "d_cat_cow", "d_jrope"]
per = COLS * ROWS
total, differ = 0, []
for theme in ("white", "black"):
    for p in range(0, (len(ids) + per - 1) // per + 1):
        wp, np_ = (os.path.join(DIR, f"{s}-{p}-{theme}.png") for s in ("web", "native"))
        if not (os.path.exists(wp) and os.path.exists(np_)):
            continue
        w = Image.open(wp).convert("RGB"); n = Image.open(np_).convert("RGB")
        if n.size != w.size:
            n = n.resize(w.size, Image.LANCZOS)
        out = Image.new("RGB", (w.width * 2 + 12, w.height + 30), (128, 128, 128))
        out.paste(w, (0, 30)); out.paste(n, (w.width + 12, 30))
        d = ImageDraw.Draw(out)
        d.text((8, 9), f"web  page {p}  {theme}", fill=(255, 255, 255))
        d.text((w.width + 20, 9), "native", fill=(255, 255, 255))
        # Page 0 is the closer look: 3 x 3 at 360, not counted with the rest.
        cols, cell, page_ids = (3, 360, DETAIL) if p == 0 else (COLS, CELL, ids[(p - 1) * per:p * per])
        for i, fid in enumerate(page_ids):
            r, c = divmod(i, cols)
            box = (c * cell, r * (cell + LABEL), (c + 1) * cell, r * (cell + LABEL) + cell)
            a = w.crop(box).convert("L").filter(ImageFilter.GaussianBlur(3))
            b = n.crop(box).convert("L").filter(ImageFilter.GaussianBlur(3))
            score = ImageStat.Stat(ImageChops.difference(a, b)).mean[0]
            total += p > 0
            if score > TH and p > 0:
                differ.append((theme, fid, round(score, 1)))
                for x0 in (0, w.width + 12):
                    d.rectangle((x0 + box[0], 30 + box[1], x0 + box[2] - 1, 30 + box[3] - 1), outline=(229, 50, 45), width=2)
        out.save(os.path.join(DIR, f"compare-{p}-{theme}.png"), optimize=True)
        print(os.path.join(DIR, f"compare-{p}-{theme}.png"))
print(f"{total - len(differ)} of {total} figures match (threshold {TH})")
for t, fid, s in differ:
    print(f"  differs: {fid} ({t}) {s}")
