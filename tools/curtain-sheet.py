#!/usr/bin/env python3
"""The launch curtain's contact sheet: the frames the curtain job held (docs/swift/screens/curtain/
f<ms>.png, pulled from its log by tools/screens-from-log.py) side by side, each under its time.

  python3 tools/curtain-sheet.py [frames dir] [out.png] [columns]
"""
import sys, glob, os, re
from PIL import Image, ImageDraw, ImageFont
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
d = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, 'docs/swift/screens/curtain')
out = sys.argv[2] if len(sys.argv) > 2 else os.path.join(ROOT, 'docs/swift/screens/curtain-sheet.png')
cols = int(sys.argv[3]) if len(sys.argv) > 3 else 6
fs = sorted(glob.glob(os.path.join(d, 'f*.png')), key=lambda f: int(re.findall(r'f(\d+)', os.path.basename(f))[0]))
ims = [Image.open(f).convert('RGB') for f in fs]
w = 240; h = round(ims[0].height * w / ims[0].width)
pad, lab = 12, 30
rows = (len(ims) + cols - 1) // cols
S = Image.new('RGB', (cols * (w + pad) + pad, rows * (h + pad + lab) + pad), (243, 240, 232))
dr = ImageDraw.Draw(S)
font = None
for f in ['/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf', '/System/Library/Fonts/Helvetica.ttc']:
    if os.path.exists(f): font = ImageFont.truetype(f, 18); break
for i, (f, im) in enumerate(zip(fs, ims)):
    x = pad + (i % cols) * (w + pad); y = pad + (i // cols) * (h + pad + lab)
    S.paste(im.resize((w, h), Image.LANCZOS), (x, y + lab))
    dr.text((x, y + 5), f"{int(re.findall(r'f(\d+)', os.path.basename(f))[0])} ms", fill=(10, 10, 10), font=font)
S.save(out, optimize=True)
print(out, S.size, len(ims), 'frames')
