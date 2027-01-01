"""lights.py ABCDE: Train's first screen with the man under five different lights, both themes, to choose from.
Runs in a folder with the man's `m.json` beside `f9/spin/b-face.png` (the surface, by spin/man.py) and the screenshots `front-{white,black}.png`."""
import os,sys
os.environ.update(TAG='b',ROT='1.33',WHO='m')
sys.path.insert(0,os.path.join(os.path.dirname(os.path.abspath(__file__)),'film'))
import numpy as np,cv2
from PIL import Image,ImageDraw,ImageFont
import face as F
nz=lambda v:np.array(v,'f4')/np.linalg.norm(v)
ss=lambda a,b,v:(lambda t:t*t*(3-2*t))(np.clip((v-a)/(b-a),0,1))
B=lambda a,s:cv2.GaussianBlur(a,(0,0),s) if s>.3 else a
def prep():
    A=np.asarray(Image.open('../f9/spin/b-face.png').convert('RGB'),'f4')[:2250]; W=3000; pm=3000/.56
    X,Y,r=F.where('m'); cx,cy,R=(X+.28)*pm,(1.02-Y)*pm,r*pm
    A=F.shut(A,'m',cx,cy,R); h=(A.sum(-1)>30).astype('f4'); N=(A/127.5-1)*h[...,None]
    y=(np.arange(2250)/3000)[:,None]
    def nb(s): 
        w=np.maximum(B(h,s),1e-3)[...,None]; return B(N,s)/w
    lv=[1.2,10,34,90,150]; L=[nb(s) for s in lv]; q=np.interp(y,[.23,.30,.37,.46,.60],[0,.35,1.5,3,4])   # clear at the face, ever softer below the neck
    M=sum(L[i]*np.clip(1-abs(q-i),0,1)[...,None] for i in range(5)); unit=lambda v:v/(np.linalg.norm(v,axis=-1,keepdims=True)+1e-6)
    f=unit(M); s=unit(nb(14)*(1-np.clip(q-1,0,1))[...,None]+M*np.clip(q-1,0,1)[...,None])
    def cur(v,k): return (np.gradient(v[...,0],axis=1)-np.gradient(v[...,1],axis=0))*k
    c1=np.clip(cur(B(f,3),20),-1,1)*(1-ss(.27,.36,y)); c2=np.clip(cur(s,36),-1,1)*(1-ss(.33,.44,y))
    lash=F.lash(np.ones_like(h),'m',cx,cy,R)
    np.savez('p.npz',f=f.astype('f4'),s=s.astype('f4'),h=h,c1=c1.astype('f4'),c2=c2.astype('f4'),lash=lash)
if not os.path.exists('p.npz'): prep()
P=np.load('p.npz'); f,s,h,c1,c2,lash=[P[k] for k in('f','s','h','c1','c2','lash')]; y=(np.arange(2250)/3000)[:,None]
h=cv2.erode(h,np.ones((5,5))); ed=ss(3,22,cv2.distanceTransform((h>.5).astype('u1'),cv2.DIST_L2,5)); c1=c1*ed; c2=c2*ed
ao=np.clip(1+.9*np.minimum(c1,0)+.8*np.minimum(c2,0),.12,1)*np.minimum(lash,1)
def dif(d,wrap=0,v=None): return np.clip(((f*.7+s*.3 if v is None else v)@nz(d)+wrap)/(1+wrap),0,1)
def spec(d,p,v=f): H_=nz(nz(d)+np.array([0,0,1])); return np.clip(v@H_,0,1)**p
def rim(d,p): return np.clip(1-f[...,2],0,1)**p*np.clip(f@nz(d),0,1)
C=lambda x:((np.array([x>>16&255,x>>8&255,x&255],'f4')/255)**2.2)
STOPS=[(0xffffff,0),(0xfbfaff,18),(0xf3eefd,30),(0xe4daf9,40),(0xcdbbf3,48),(0xac90e6,55),(0x8460d2,61.5),(0x5c35ae,67),(0x391b7a,72.5),(0x210e4a,78),(0x130829,84),(0x0c0519,92),(0x0a0414,100)]
def light(name,ink):
    w=ink=='white'; col=np.zeros(h.shape+(3,),'f4')
    amb=C(0x140c20) if w else C(0x1c1c1f); add=lambda k,c:np.add(col,(k*ao)[...,None]*c,out=col)
    hi=(lambda vio,grey:C(vio if w else grey))
    col+=amb*(.6+.4*ao)[...,None]
    if name=='A':   # from behind: the edge only
        add(rim([-.8,.55,-.1],2.2)*1.5,hi(0xe6d8ff,0xffffff)); add(rim([.8,.5,-.2],3)*.9,hi(0xcdb6ff,0xe8e8ec)); add(dif([-.75,.6,-.15])**2*.10,hi(0x9a78e8,0xb0b0b8))
    if name=='F':   # A, with a little of B on the face; on white the edge is a deeper violet, so it holds against the page
        k=.5 if w else 1
        add(rim([-.8,.55,-.1],2.2)*1.5*k,hi(0xa98af0,0xffffff)); add(rim([.8,.5,-.2],3)*.9*k,hi(0xa98af0,0xe8e8ec)); add(dif([-.75,.6,-.15])**2*.10,hi(0x7d55dd,0xb0b0b8))
        add(dif([.72,.48,.42],.05)**2*.17,hi(0xb79cf5,0xd2d0d2)); add(spec([.8,.55,.3],26)*.07,hi(0xffffff,0xffffff))
    if name=='B':   # a big soft lamp in front and above
        add(dif([.72,.48,.42],.12)**1.5*.42,hi(0xc9b4f2,0xd2d0d2)); add(spec([.8,.55,.3],26)*.13,hi(0xffffff,0xffffff)); add(rim([-.9,.4,0],3)*.5,hi(0xb79cf5,0xc8c8cc))
    if name=='C':   # straight down
        add(dif([.10,.98,.18],.0)**1.3*.62,hi(0xdccdfb,0xe2e0e0)); add(spec([0,1,.25],30)*.16,hi(0xffffff,0xffffff)); add(rim([0,.5,0],3)*.12,hi(0xb79cf5,0xb8b8bc))
    if name=='D':   # two colours on the edges: the tab's violet in front, blue behind, the rest dark
        add(dif([.95,.25,.02],.0)**2.2*.55,C(0xB04DFF)); add(dif([-.95,.35,-.05],.0)**2.2*.50,C(0x3F8CF6)); add(rim([1,.2,0],2.2)*.9,C(0xe3b0ff)); add(rim([-1,.3,0],2.2)*.9,C(0xa8d0ff))
    if name=='E':   # bright all round: the same body, pale
        add(dif([.35,.72,.60],.45)**1.25*.85,hi(0xe9defc,0xdcdadb)); add(dif([-.8,.3,.3],.3)*.10,hi(0x9a78e8,0x9a9aa2)); add(spec([.3,.8,.5],20)*.06,hi(0xffffff,0xffffff))
    g=np.clip(col,0,None); g=g/(1+.25*g); rgb=np.clip(g,0,1)**(1/2.2)
    if w:           # the page's own colour comes up through the body as it goes down
        yy=(y*611.5+104)/844*100; pc=np.stack([np.interp(yy,[a for _,a in STOPS],[(k>>z)&255 for k,_ in STOPS]) for z in(16,8,0)],-1)/255; t=ss(.27,.50,y)[...,None]; rgb=rgb*(1-t)+(rgb*.55+.42)*pc*t
    # edges go softer down the body, and it fades into the page
    al=h.copy(); pmul=np.dstack([rgb*al[...,None],al]).astype('f4'); lv=[1.1,8,22,46]; L=[B(pmul,k) for k in lv]; q=np.interp(y,[.24,.34,.44,.60],[0,1,2,3])
    o=sum(L[i]*np.clip(1-abs(q-i),0,1)[...,None] for i in range(4)); o*=(1-ss(.40,.70,y))[...,None]; return o
def page(ink):
    p=np.asarray(Image.open(f'../animaudit/p/front-{ink}.png').convert('RGB'),'f4'); H,W=p.shape[:2]; Y=(np.arange(H)+.5)/H*100
    if ink=='white': g=np.stack([np.interp(Y,[a for _,a in STOPS],[(k>>z)&255 for k,_ in STOPS]) for z in(16,8,0)],-1)[:,None]
    else: g=np.median(p[:,690:778],1)[:,None]; g=cv2.GaussianBlur(g.astype('f4'),(1,0),0) if 0 else np.median(g,0)[None]
    hh=place(np.dstack([h]*4))[...,0]; m=(cv2.dilate(hh,np.ones((41,41)))>.01).astype('f4'); yy=np.arange(H)[:,None]; m=B(m,5)*(1-ss(1030,1062,yy)); return p*(1-m[...,None])+g*m[...,None]
def place(o,H=1688,W=780):
    k=611.5*2/3000; small=cv2.resize(o,None,fx=k,fy=k,interpolation=cv2.INTER_AREA); out=np.zeros((H,W,4),'f4'); x=-80; y0=208
    hh=min(small.shape[0],H-y0); out[y0:y0+hh]=small[:hh,80:80+W] if small.shape[1]>=80+W else 0; return out
def dots(im):
    k=4; lay=Image.new('L',(780*k,1688*k)); d=ImageDraw.Draw(lay)
    for x,yy in((299.8,184),(235.8,328),(329.8,430)): d.ellipse([(x-4.5)*2*k,(yy-4.5)*2*k,(x+4.5)*2*k,(yy+4.5)*2*k],fill=255)
    im.paste((255,214,10),(0,0),lay.resize((780,1688),Image.LANCZOS)); return im
if __name__=='__main__':
    for ink in('white','black'):
        bg=page(ink)
        for n in sys.argv[1]:
            o=place(light(n,ink)); im=o[...,:3]*255+bg*(1-o[...,3:]); dots(Image.fromarray(im.clip(0,255).astype('u1'))).save(f'{n}-{ink}.png')
        Image.open(f'../animaudit/p/front-{ink}.png').convert('RGB').save(f'0-{ink}.png')
    s=Image.new('RGB',(6*400,2*866),'#888')
    for i,ink in enumerate(('white','black')):
        for j,n in enumerate('0ABCDE'): s.paste(Image.open(f'{n}-{ink}.png').resize((396,857)),(j*400,i*866))
    s.save('all.png')
