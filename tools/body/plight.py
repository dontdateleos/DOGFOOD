import sys,numpy as np
from PIL import Image,ImageDraw
from scipy.ndimage import gaussian_filter as G
ss=lambda a,b,v:(lambda t:t*t*(3-2*t))(np.clip((v-a)/(b-a),0,1))
nz=lambda v:np.array(v,'f4')/np.linalg.norm(v)
def light(n,out,black=False,acid=(200,255,0),mist=None,depth=.55,fill=None,alpha=1,glow=1,rot=.42):
    N=np.asarray(Image.open(f'r-pose-{n}-n.png').convert('RGB'),'f4');A=np.asarray(Image.open(f'r-pose-{n}-a.png').convert('RGB'),'f4')/255
    h=(N.sum(-1)>30).astype('f4');N=N/127.5-1;H,W=h.shape;wear=A[...,1]*h;d=A[...,2]
    bl=lambda s:np.stack([G(N[...,i]*h,s)/np.maximum(G(h,s),1e-3) for i in range(3)],-1)
    N0,N1=bl(1.1),bl(11);w=G(wear,2)[...,None];N=N0*(1-w)+N1*w;N/=np.linalg.norm(N,axis=-1,keepdims=True)+1e-6
    fres=np.clip(1-N[...,2],0,1);diff=np.clip(N@nz([-.4,.8,.45]),0,1)
    k=.035+.20*diff**1.4+.62*(np.clip(N@nz([-.6,.65,.45]),0,1)**14*.6+np.clip(N@nz([.75,.4,.35]),0,1)**20*.4)+.16*fres**2.5
    k=k*(1-.35*w[...,0])+.035*w[...,0]
    dm=d[h>.5];lo,hi=np.percentile(dm,3),np.percentile(dm,85);far=(1-ss(lo,lo+(hi-lo)*.75,d))*depth
    y=np.linspace(0,1,H)[:,None];ys=np.where(h.any(1))[0];y0,y1=ys[0]/H,ys[-1]/H;t=np.clip((y-y0)/(y1-y0),0,1)
    mm=np.zeros((H,W)) if mist is None else ss(mist[0],mist[1],t)*np.ones((1,W))
    m=np.clip(.42+.42*diff**1.5+.5*fres**1.6,0,1);a=np.clip(far+mm*(1-far),0,1);tone=np.clip(k*(1-a)+m*a,0,1)
    D,L=((34,34,35),(238,238,234)) if black else ((12,11,12),(226,226,223));D,L=np.array(D,'f4'),np.array(L,'f4');rgb=D*(1-tone[...,None])+L*tone[...,None]
    g=np.clip(G(A[...,0]*h,5)*1.15,0,1)*glow
    if fill is not None: g=np.maximum(g,ss(1-fill-.012,1-fill+.012,t)*h*.95)
    lit=np.array(acid,'f4')*(.50+.5*diff+.35*fres**2)[...,None];lit=np.clip(lit,0,255);gg=(ss(.12,.85,g)*.93)[...,None];rgb=rgb*(1-gg)+lit*gg
    pm=np.dstack([rgb*h[...,None],h]);q=np.clip(mm*2.6+far*1.0,0,3);lv=[1,4,11,22];acc=np.zeros_like(pm)
    for i,s in enumerate(lv): acc+=G(pm,(s,s,0))*np.clip(1-np.abs(q-i),0,1)[...,None]
    al=acc[...,3];c=acc[...,:3]/np.maximum(al,1e-3)[...,None];al=al*(1-mm*.9)*alpha
    if (gg>.1).any():
        hg=G(gg[...,0],26)*.55;ha=np.clip(hg,0,.5)*(1-al);nal=al+ha;c=(c*al[...,None]+np.array(acid,'f4')*ha[...,None])/np.maximum(nal,1e-3)[...,None];al=nal
    im=Image.fromarray(np.dstack([np.clip(c,0,255),np.clip(al*255,0,255)]).astype('u1'))
    try: e=np.asarray(Image.open(f'r-pose-{n}-e.png').convert('RGB'),'f4')/255
    except FileNotFoundError: return im.save(out)
    ink=np.array((150,150,150) if black else (60,60,62),'f4')
    lay=lambda a_,col:Image.fromarray(np.dstack([np.ones((H,W,3))*np.array(col),np.clip(a_*255,0,255)]).astype('u1'))
    pl=G(e[...,1],2.0);ring=np.clip(pl-G(e[...,1],1)*0,0,1)
    bg=lay(pl*(.9 if n=='lunge' else .20)*alpha,ink if n!='lunge' else ((90,90,92) if black else (28,28,30)))
    if n!='lunge': im=Image.alpha_composite(bg,im)
    else: im=Image.alpha_composite(im,bg)
    im=Image.alpha_composite(im,lay(G(e[...,0],.8)*.95*alpha,(190,190,188) if black else (40,40,42)))
    im.save(out)
def plate(n,out,y,z,rot,black=False,alpha=1):  # the near plate: a clear disc, so the body shows through it
    im=Image.open(out);S=1500/1.42;X=lambda p:750+(p[0]*np.cos(rot)+p[2]*np.sin(rot))*S;Y=lambda p:(1.36-p[1])*S
    th=np.linspace(0,2*np.pi,200);ly=Image.new('RGBA',(3000,3000),(0,)*4);dr=ImageDraw.Draw(ly);c=(235,235,232) if black else (20,20,22)
    for r,fa,la,wd in((.127,20,215,7),(.05,0,120,4),(.017,200,220,3)):
        P=[(2*X((-.46,0,z+r*np.cos(q))),2*Y((0,y+r*np.sin(q),0))) for q in th];dr.polygon(P,fill=c+(int(fa*alpha),));dr.line(P+P[:2],fill=c+(int(la*alpha),),width=wd)
    Image.alpha_composite(im,ly.resize((1500,1500),Image.LANCZOS)).save(out)
