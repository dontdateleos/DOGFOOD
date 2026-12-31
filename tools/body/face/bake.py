import sys,runpy,os,importlib
import numpy as np
from PIL import Image
sys.path.insert(0,'.')
who=sys.argv[1]
FADE={'male':(.42,.57,.72,.94),'female':(.36,.50,.64,.84)}
g=runpy.run_path('man.py' if who=='male' else 'woman.py')
for mode,(d,l) in {'white':((15,11,13),(229,226,231)),'black':((46,44,48),(236,235,238))}.items():
    t=f'tmp-{who}.png'; g['bust']('m' if who=='male' else 'f',t,dark=d,light=l)
    a=np.asarray(Image.open(t)).astype('f4'); h=a.shape[0]; a[...,3]*=np.interp((np.arange(h)+.5)/h,FADE[who],(1,.733,.333,0))[:,None]
    Image.fromarray(np.clip(a,0,255).astype('u1')).save(f'o/front-{who}-{mode}.png')
