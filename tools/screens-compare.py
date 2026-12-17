#!/usr/bin/env python3
"""Side-by-side web | native screenshots: docs/swift/screens/compare/<screen>-<theme>.png.

Web shots are 780×1688 (390×844 at 2x). Native shots come from an iPhone 14 simulator at 3x
(1170×2532); they are scaled to 780 wide. Status bar and home indicator differences are expected.
Usage: python3 tools/screens-compare.py [screen ...]
"""
import os, sys
from PIL import Image, ImageDraw

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "docs", "swift", "screens")
WEB, NATIVE, OUT = (os.path.join(ROOT, d) for d in ("web", "native", "compare"))
os.makedirs(OUT, exist_ok=True)
want = set(sys.argv[1:])
for name in sorted(os.listdir(NATIVE)):
    if not name.endswith(".png"):
        continue
    stem = name[:-4]
    if want and stem.rsplit("-", 1)[0] not in want:
        continue
    wpath = os.path.join(WEB, name)
    if not os.path.exists(wpath):
        continue
    w = Image.open(wpath).convert("RGB")
    n = Image.open(os.path.join(NATIVE, name)).convert("RGB")
    n = n.resize((w.width, round(n.height * w.width / n.width)), Image.LANCZOS)
    h = max(w.height, n.height)
    out = Image.new("RGB", (w.width * 2 + 12, h + 40), (128, 128, 128))
    out.paste(w, (0, 40)); out.paste(n, (w.width + 12, 40))
    d = ImageDraw.Draw(out)
    d.text((10, 12), f"web  {stem}", fill=(255, 255, 255))
    d.text((w.width + 22, 12), "native", fill=(255, 255, 255))
    out.save(os.path.join(OUT, name), optimize=True)
    print(os.path.join(OUT, name))
