"""Train's figure as the app ships it: front-{male,female}-{white,black}.png, the bottom faded to nothing.
   app-front.py <folder with m-prof.png> <folder with r-f-prof-n.png and -p.png> <out folder>"""
import os, sys, runpy
import numpy as np
from PIL import Image
here = os.path.dirname(os.path.abspath(__file__)); man, woman, out = map(os.path.abspath, sys.argv[1:4])
TONES = {'white': ((15, 11, 13), (229, 226, 231)), 'black': ((46, 44, 48), (236, 235, 238))}
# How far down the picture the mist has thinned, and to what.
FADE = {'male': (.42, .57, .72, .94), 'female': (.36, .50, .64, .84)}
def bake(src, dst, at):
    a = np.asarray(Image.open(src)).astype('f4'); h = a.shape[0]
    a[..., 3] *= np.interp((np.arange(h) + .5) / h, at, (1, .733, .333, 0))[:, None]
    # noise under one step, so the long fade never bands
    n = np.random.default_rng(1).random(a.shape[:2]); a[..., 3] = np.where(a[..., 3] > 0, np.floor(a[..., 3] + n), 0)
    a = np.clip(a, 0, 255).astype('u1'); a[a[..., 3] == 0] = 0
    Image.fromarray(a).save(dst, optimize=True); os.remove(src)
for who, folder, script, key in (('male', man, 'bust/light.py', 'm'), ('female', woman, 'head.py', 'f')):
    here_script = os.path.join(here, script)
    os.chdir(here if who == 'female' else folder); g = runpy.run_path(here_script)
    os.chdir(folder)
    for mode, (dark, light) in TONES.items():
        g['bust'](key, 'front-tmp.png', dark=dark, light=light); bake('front-tmp.png', os.path.join(out, f'front-{who}-{mode}.png'), FADE[who])
