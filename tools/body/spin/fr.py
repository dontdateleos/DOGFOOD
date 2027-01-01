import sys,man
import numpy as np
from PIL import Image
t=sys.argv[1]; man.bust('m',t+'-t.png'); a=np.asarray(Image.open(t+'-t.png')).astype('f4'); h=a.shape[0]
a[...,3]*=np.interp((np.arange(h)+.5)/h,(.42,.57,.72,.94),(1,.733,.333,0))[:,None]; Image.fromarray(np.clip(a,0,255).astype('u1')).save(t+'-t.png')
