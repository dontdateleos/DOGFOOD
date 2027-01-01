"""lit.py <man|woman folder> <out> <who> <tag> <turn> <lift>: one angle lit from behind (light A, the owner's pick), both themes.
Reads <folder>/<tag>-prof.png (the surface) and m.json or mesh.json beside it; writes <out>/<who>-<ink>-<tag>.npy for film.py:
colours times cover. On white the page's own colour is put on later, by film.py and by the app. In Studio Black the light is violet."""
import os,sys
src,out,who,tag,turn,lift=sys.argv[1:7]
w='m' if who=='male' else 'f'; os.environ.update(TAG=tag,ROT=turn,PITCH=lift,WHO=w)
here=os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0,here); os.chdir(src)
import numpy as np,cv2
from PIL import Image
import face as F
cv2.setNumThreads(1)
nz=lambda v:np.array(v,'f4')/np.linalg.norm(v)
ss=lambda a,b,v:(lambda t:t*t*(3-2*t))(np.clip((v-a)/(b-a),0,1))
B=lambda a,s:cv2.GaussianBlur(a,(0,0),s)
C=lambda x:((np.array([x>>16&255,x>>8&255,x&255],'f4')/255)**2.2)
unit=lambda v:v/(np.linalg.norm(v,axis=-1,keepdims=True)+1e-6)
A=np.asarray(Image.open(tag+'-prof.png').convert('RGB'),'f4'); H,W=A.shape[:2]; pm=H/.56
X,Y,r=F.where(w); cx,cy,R=(X+W/2/pm)*pm,(1.02-Y)*pm,r*pm; eye=F.EYE>=.42
if eye: A=F.shut(A,w,cx,cy,R)
raw=(A.sum(-1)>30).astype('u1'); N=(A/127.5-1)*raw[...,None]; h=raw.astype('f4'); y=(np.arange(H,dtype='f4')/H)[:,None]; xx=np.arange(W)[None]
# the chest is a plain mannequin's, its outline too
dt=lambda a:cv2.distanceTransform(a.astype('u1'),cv2.DIST_L2,5)
op=(dt(~(dt(h>.5)>150))<=150).astype('f4'); b=ss(.38,.46,y)*(1-ss(.60,.68,y))*ss(.50*W,.58*W,xx)
h=np.clip(cv2.erode(h,np.ones((3,3)))*(1-b)+B(op,6)*b,0,1).astype('f4')
def nb(s): return B(N.astype('f4'),s)/np.maximum(B(raw.astype('f4'),s),1e-3)[...,None]
lv=[.7,5,17,45,75]; L=[nb(s) for s in lv]; q=np.interp(y,[.23,.30,.37,.46,.60],[0,.35,1.5,3,4])
M=sum(L[i]*np.clip(1-abs(q-i),0,1)[...,None] for i in range(5)); f=unit(M); k=np.clip(q-1,0,1)[...,None]; s=unit(nb(7)*(1-k)+M*k)
cur=lambda v,g:(np.gradient(v[...,0],axis=1)-np.gradient(v[...,1],axis=0))*g
ed=ss(2,11,dt(h>.5)); c1=np.clip(cur(B(f,1.5),10),-1,1)*(1-ss(.27,.36,y))*ed; c2=np.clip(cur(s,18),-1,1)*(1-ss(.33,.44,y))*ed
ao=np.clip(1+.9*np.minimum(c1,0)+.8*np.minimum(c2,0),.12,1)
if eye: ao=ao*np.minimum(F.lash(np.ones_like(h),w,cx,cy,R),1)
def rim(d,p): return np.clip(1-f[...,2],0,1)**p*np.clip(f@nz(d),0,1)
back=np.clip((f*.7+s*.3)@nz([-.75,.6,-.15]),0,1)**2
T={'white':(0x140c20,0xe6d8ff,0xcdb6ff,0x9a78e8,.10),'black':(0x1a1030,0xdcc8ff,0xb98cff,0x8a3cff,.14)}
f0,f1=(.40,.70) if w=='m' else (.38,.64)
for ink,(amb,r1,r2,d,g) in T.items():
    col=C(amb)*(.6+.4*ao)[...,None]
    for v,c in((rim([-.8,.55,-.1],2.2)*1.5,r1),(rim([.8,.5,-.2],3)*.9,r2),(back*g,d)): col=col+(v*ao)[...,None]*C(c)
    rgb=np.clip(col/(1+.25*col),0,1)**(1/2.2)
    if ink=='white': t=ss(.27,.50,y)[...,None]; rgb=rgb*(1-t)+(rgb*.55+.42)*t      # the page comes up through the body as it goes down
    p=np.dstack([rgb*h[...,None],h]).astype('f4'); G=[B(p,v) for v in(.6,4,11,23)]; q=np.interp(y,[.24,.34,.44,.60],[0,1,2,3])
    o=sum(G[i]*np.clip(1-abs(q-i),0,1)[...,None] for i in range(4))*(1-ss(f0,f1,y))[...,None]
    np.save(f'{out}/{who}-{ink}-{tag}.npy',np.rint(np.clip(o*255,0,255)).astype('u1'))
