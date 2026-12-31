"""Train's figure in White: the neutral picture made very dark violet, melting from the chest down, and already
multiplied by the page's gradient behind it (Wash.swift, trainStops), so the app draws it as a plain picture.
python3 violet.py male|female from.png to.png"""
import sys
import numpy as np
from PIL import Image
STOPS = [(0xffffff, 0), (0xfbfaff, 18), (0xf3eefd, 30), (0xe4daf9, 40), (0xcdbbf3, 48), (0xac90e6, 55), (0x8460d2, 61.5),
         (0x5c35ae, 67), (0x391b7a, 72.5), (0x210e4a, 78), (0x130829, 84), (0x0c0519, 92), (0x0a0414, 100)]
# Where the picture sits on an 844 pt screen: its top, its height; and where it melts, as parts of the picture.
WHERE = {'male': (104, 546 * 1.12, .43, .72), 'female': (102, 581 * 1.10, .40, .66)}
who, src, out = sys.argv[1:4]
top, tall, s0, s1 = WHERE[who]
a = np.asarray(Image.open(src).convert('RGBA')).astype(float)
light = a[..., :3] @ np.array([.3, .59, .11])
body = np.stack([np.interp(light, [0, 30, 100, 170, 255], c) for c in ([8, 27, 92, 164, 236], [5, 20, 74, 143, 226], [14, 37, 122, 199, 250])], -1)
h = (np.arange(a.shape[0]) + .5) / a.shape[0]
at = (top + h * tall) / 844 * 100
ground = np.stack([np.interp(at, [p for _, p in STOPS], [(c >> s) & 255 for c, _ in STOPS]) for s in (16, 8, 0)], -1)
a[..., :3] = body * ground[:, None] / 255
u = np.clip((h - s0) / (s1 - s0), 0, 1)
a[..., 3] *= (1 - u * u * (3 - 2 * u))[:, None]
Image.fromarray(np.clip(np.rint(a), 0, 255).astype('u1')).save(out, optimize=True)
