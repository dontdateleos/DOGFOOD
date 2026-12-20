#!/usr/bin/env python3
"""The launch curtain's contact sheet and film, from the frames the CI job curtain held (one every
30 ms: docs/swift/screens/curtain/f<ms>.png, pulled from its log by tools/screens-from-log.py).

  python3 tools/curtain-sheet.py           the sheet: docs/swift/screens/curtain-sheet.png
  python3 tools/curtain-sheet.py --film    also curtain/launch.mp4 and launch.gif, at real speed
                                           (needs ffmpeg)
"""
import sys, glob, os, re, subprocess, tempfile, shutil
from PIL import Image, ImageDraw, ImageFont
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
D = os.path.join(ROOT, 'docs/swift/screens/curtain')
OUT = os.path.join(ROOT, 'docs/swift/screens/curtain-sheet.png')
# The sheet's frames: the picture, each line's redraw (beats at 140, 380, 560, 695), the exit (795), the wipe.
PICK = [0, 180, 270, 330, 420, 480, 540, 600, 630, 690, 720, 750, 810, 870, 960, 1050, 1140, 1260]
ms = lambda f: int(re.findall(r'f(\d+)\.png$', f)[0])
frames = sorted(glob.glob(os.path.join(D, 'f*.png')), key=ms)
have = {ms(f): f for f in frames}
pick = [have[t] for t in PICK if t in have]
ims = [Image.open(f).convert('RGB') for f in pick]
cols, w = 6, 240
h = round(ims[0].height * w / ims[0].width)
pad, lab = 12, 30
rows = (len(ims) + cols - 1) // cols
S = Image.new('RGB', (cols * (w + pad) + pad, rows * (h + pad + lab) + pad), (243, 240, 232))
dr = ImageDraw.Draw(S)
font = None
for f in ['/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf', '/System/Library/Fonts/Helvetica.ttc']:
    if os.path.exists(f): font = ImageFont.truetype(f, 18); break
for i, (f, im) in enumerate(zip(pick, ims)):
    x = pad + (i % cols) * (w + pad); y = pad + (i // cols) * (h + pad + lab)
    S.paste(im.resize((w, h), Image.LANCZOS), (x, y + lab))
    dr.text((x, y + 5), f"{ms(f)} ms", fill=(10, 10, 10), font=font)
S.save(OUT, optimize=True)
print(OUT, S.size, len(ims), 'frames')

if '--film' in sys.argv:
    # Frames 30 ms apart played at 1000/30 fps; the first held 0.5 s (the launch screen before it)
    # and the last 0.8 s.
    tmp = tempfile.mkdtemp()
    seq = [frames[0]] * 17 + frames + [frames[-1]] * 27
    for i, f in enumerate(seq): shutil.copy(f, os.path.join(tmp, f'{i:04d}.png'))
    rate = '100/3'
    mp4, gif = os.path.join(D, 'launch.mp4'), os.path.join(D, 'launch.gif')
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-framerate', rate, '-i', os.path.join(tmp, '%04d.png'),
                    '-vf', 'scale=390:-2', '-c:v', 'libx264', '-pix_fmt', 'yuv420p', '-crf', '20', '-r', '60',
                    '-movflags', '+faststart', mp4], check=True)
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-framerate', rate, '-i', os.path.join(tmp, '%04d.png'),
                    '-vf', 'scale=300:-2:flags=lanczos,split[a][b];[a]palettegen=max_colors=64[p];[b][p]paletteuse=dither=none',
                    '-loop', '0', gif], check=True)
    shutil.rmtree(tmp)
    print(mp4, os.path.getsize(mp4)); print(gif, os.path.getsize(gif))
