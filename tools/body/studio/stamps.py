"""stamps.py <figures folder> <out folder>: the little squares beside a session's name, one for each kind, body and size.
<figures folder>/<move>-<k>-<view>-<0 man|1 woman>-640.raw: the app's own exercise figures, as the engine draws them (BodyFigure.image).
Each is a printed orange square with the figure cut out of it; only how solid it is is kept, the app gives it its colour."""
import sys,glob,os,numpy as np,cv2
from PIL import Image
sm=lambda a,b,v:(lambda t:t*t*(3-2*t))(np.clip((v-a)/(b-a),0,1))
Z=4
WHAT=dict(lift=('deadlift-0.15-side',dict(plate=(430,436,62))),press=('overhead_press-0.9-front',dict(H=.84)),squat=('goblet_squat-0.85-side',{}),run=('d_sprint-0.15-side',{}),bike=('d_bike_spin-0.15-side',dict(gear=1)),
 row=('d_rower-0.15-side',dict(foot=.80,gear=1)),flow=('d_backbend-0.9-side',dict(foot=.80)),match=('d_lat_lunge-0.9-side',dict(H=.78)),rest=('d_child-0.9-side',dict(foot=.68)))
def one(src,move,who,pt,W=.86,H=.80,foot=.90,plate=None,gear=0):
    S=pt*3; n=S*Z; gy,gx=np.mgrid[0:n,0:n].astype('f4'); py=gy/n
    rough=cv2.GaussianBlur(np.random.default_rng(5).normal(0,1,(n,n)).astype('f4'),(0,0),2.9)*6.6
    c=(1.75 if pt>40 else 1.3)*3*Z; r=np.pi/4; u=(gx*np.cos(r)+gy*np.sin(r))/c*2*np.pi; v=(gy*np.cos(r)-gx*np.sin(r))/c*2*np.pi; scr=(np.cos(u)+np.cos(v))/4+.5
    a=np.fromfile(f'{src}/{move}-{who}-640.raw','u1').reshape(640,640,4).astype('f4')/255; a=np.pad(a,((320,320),(320,320),(0,0))); Y,X=np.mgrid[-320:960,-320:960]
    K=1-np.asarray(Image.open(f'{src}/{move[:-5]}-gear.png').convert('L'),'f4')/255 if gear else np.zeros((1280,1280),'f4')
    Q=R=np.zeros((1280,1280),'f4')
    if plate:   # the weight drawn as one, in front of the legs
        k=np.hypot(X-plate[0],Y-plate[1])/plate[2]; R=(k<1.14).astype('f4'); Q=np.where(k>1.14,0,np.where(k>1.0,.97,np.where(k>.74,.03,np.where(k>.24,.66,.03)))).astype('f4')
    A=a[...,3]; C=a[...,:3]; l=C.mean(-1)/np.maximum(A,1e-3); lime=np.clip((C[...,1]-C[...,2])*3,0,1); m=(A>.5)|(R>.5)|(K>.5); ys,xs=np.where(m); w,h=xs.max()-xs.min(),ys.max()-ys.min(); k=min(W*n/w,H*n/h)
    M=np.float32([[k,0,.5*n-k*(xs.max()+xs.min())/2],[0,k,foot*n-k*ys.max()]]); wr=lambda q:cv2.warpAffine(q.astype('f4'),M,(n,n),flags=cv2.INTER_AREA)
    A,l,g=sm(.3,.8,wr(A)),wr(np.clip((l-.06)/.30,0,1)*(A>.3)),wr(lime)
    d=.97-.30*sm(.35,1,py); f=.42*(1-l)*(1-g)*(.35+.65*sm(.2,.9,py)); d=d*(1-A)+f*A; d=d*(1-wr(K)*(1-A))+.03*wr(K)*(1-A); d=d*(1-wr(R))+wr(Q); d=np.clip(d,0,1)**.9*.94+.03
    m=np.clip((d-(1-scr)*.98-.01+.03*rough/5)*6+.5,0,1)*(d>.05); e=np.minimum(np.minimum(gx,n-gx),np.minimum(gy,n-gy)); m=m*np.clip((e+rough-Z)/2,0,1)
    return cv2.resize(m.astype('f4'),(S,S),interpolation=cv2.INTER_AREA)
if __name__=='__main__':
    src,out=sys.argv[1:3]
    for s,(move,o) in WHAT.items():
        for w,who in enumerate(('male','female')):
            for pt in (48,28):
                m=np.rint(one(src,move,w,pt,**o)*255).astype('u1'); Image.fromarray(np.dstack([np.zeros_like(m),m]),'LA').save(f'{out}/stamp-{s}-{who}-{pt}@3x.png',optimize=True)
