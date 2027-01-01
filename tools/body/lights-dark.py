"""dark.py: light A in Studio Black four ways, grey to a violet top. Runs beside lights.py, where that runs."""
import sys,os; sys.argv=['lights.py','']
from lights import *
def body(k):
    col=np.zeros(h.shape+(3,),'f4'); add=lambda m,c:np.add(col,(m*ao)[...,None]*C(c),out=col)
    amb,r1,r2,d=k; col+=C(amb)*(.6+.4*ao)[...,None]
    add(rim([-.8,.55,-.1],2.2)*1.5,r1); add(rim([.8,.5,-.2],3)*.9,r2); add(dif([-.75,.6,-.15])**2*.14,d)
    rgb=np.clip(col/(1+.25*col),0,1)**(1/2.2); pm=np.dstack([rgb*h[...,None],h]).astype('f4'); L=[B(pm,s) for s in(1.1,8,22,46)]; q=np.interp(y,[.24,.34,.44,.60],[0,1,2,3])
    o=sum(L[i]*np.clip(1-abs(q-i),0,1)[...,None] for i in range(4)); return place(o*(1-ss(.40,.70,y))[...,None])
bg=page('black'); base=np.median(bg[:,690:778].reshape(-1,3),0); H,W=bg.shape[:2]
m=np.clip((bg.max(-1)-base.max()-3)/(238-base.max()),0,1)[...,None]; ink=np.where(m>.02,(bg-base*(1-m))/np.maximum(m,.02),0)
Y=(np.arange(H)+.5)/H
def ground(stops): return np.stack([np.interp(Y,[p for _,p in stops],[(c>>z)&255 for c,_ in stops]) for z in(16,8,0)],-1)[:,None].repeat(W,1)
def glow():
    yy,xx=np.mgrid[0:H,0:W].astype('f4'); g=np.exp(-((xx-560)/430)**2-((yy-560)/430)**2)[...,None]; return base+(np.array([92,24,190],'f4')-base)*g*.62
V=(0x1a1030,0xdcc8ff,0xb98cff,0x8a3cff)
T=[('1 · Grey, as drawn',None,None),('2 · Violet light',V,None),('3 · Violet light and glow',V,glow()),('4 · Violet top, like other tabs',(0x12081f,0xf0e6ff,0xd9c2ff,0xa060ff),ground([(0x7D17F5,0),(0x7D17F5,.30),(0x5f12bb,.40),(0x350b68,.51),(0x180730,.61),(0x0c0a0e,.72),(0x0c0c0c,1)]))]
f0=ImageFont.truetype('/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf',30) if os.path.exists('/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf') else ImageFont.load_default(30)
s=Image.new('RGB',(2*640+40,2*1200+20),'#8b8b90'); d=ImageDraw.Draw(s)
for i,(t,k,g) in enumerate(T):
    if k is None: im=Image.open('A-black.png')
    else:
        b=bg if g is None else g*(1-m)+ink*m; o=body(k); im=dots(Image.fromarray((o[...,:3]*255+b*(1-o[...,3:])).clip(0,255).astype('u1')))
    x,yy=30+i%2*640,16+i//2*1200; d.text((x,yy+8),t,font=f0,fill='white'); s.paste(im.crop((0,70,780,1540)).resize((600,1131),Image.LANCZOS),(x,yy+56))
s.save('dark-a.png')
