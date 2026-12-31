import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter as G
def get(n):
    N=np.asarray(Image.open(f'r-{n}-n.png').convert('RGB'),'f4'); P=np.asarray(Image.open(f'r-{n}-p.png').convert('RGB'),'f4')/255; hit=(N.sum(-1)>30).astype('f4'); return N/127.5-1,P,hit
def nz(v): v=np.array(v,'f4'); return v/np.linalg.norm(v)
def bust(who,out,dark,light,ground,t0=.10,t1=.86):
    N,P,h=get(who+'-side'); H,W=h.shape
    # chest: a smooth, featureless front (as if in a fitted top): outline opened with a big disc, shading blurred
    from scipy.ndimage import distance_transform_edt as D
    R=150; op=(D(~(D(h>.5)>R))<=R).astype('f4'); yy=np.linspace(0,1,H)[:,None]; ss=lambda a,b,v:(lambda t:t*t*(3-2*t))(np.clip((v-a)/(b-a),0,1))
    b=ss(.38,.46,yy)*(1-ss(.60,.68,yy)); xx=np.arange(W)[None]; b=b*ss(.50*W,.58*W,xx)
    NB=np.stack([G(N[...,i]*h,30)/np.maximum(G(h,30),1e-3) for i in range(3)],-1); N=N*(1-b[...,None])+NB*b[...,None]
    h=np.clip(h*(1-b)+G(op,6)*b,0,1)
    N=np.stack([G(N[...,i],1.5) for i in range(3)],-1); N/=np.linalg.norm(N,axis=-1,keepdims=True)+1e-6
    y=np.linspace(0,1,H)[:,None]; t=np.clip((y-.30)/(.84-.30),0,1)  # how far into the mist
    hv=nz([-.7,.55,.45]); hv2=nz([.75,.35,.35])
    spec=np.clip(N@hv,0,1)**14*.55+np.clip(N@hv2,0,1)**22*.35; diff=np.clip(N@nz([-.4,.8,.45]),0,1); fres=np.clip(1-N[...,2],0,1)
    k=np.clip(.03+.10*diff+.42*spec+.10*fres**3,0,1)            # head: almost black, a few soft lights
    m=np.clip(.40+.42*diff**1.5+.55*fres**1.6,0,1)               # below: lit through, edges dissolving
    a=np.clip(t*1.45,0,1); a=a*a*(3-2*a); tone=k*(1-a)+m*a
    d,l=np.array(dark,'f4'),np.array(light,'f4'); rgb=d*(1-tone[...,None])+l*tone[...,None]
    # the outline softens as it falls
    acc=np.zeros((H,W,4),'f4'); pm=np.dstack([rgb*h[...,None],h]); lv=[1,5,12,24,40]; bl=[G(pm,(s,s,0)) for s in lv]; q=np.clip((y-.26)/.55,0,1)*(len(lv)-1.001)
    for i in range(len(lv)-1):
        w=np.clip(1-np.abs(q-i),0,1)[...,None]; acc+=bl[i]*w
    acc+=bl[-1]*np.clip(q-(len(lv)-2),0,1)[...,None]
    al=acc[...,3:]; c=acc[...,:3]/np.maximum(al,1e-3); fade=1-np.clip((y-.40)/(.95-.40),0,1)**1.15; al=al*fade[...,None]
    Image.fromarray(np.dstack([np.clip(c,0,255),np.clip(al*255,0,255)]).astype('u1')).save(out)

NAME={'m':'male','f':'female'}
for w in 'mf':
    bust(w,f'front-{NAME[w]}-white.png',(12,11,12),(228,228,226),None); bust(w,f'front-{NAME[w]}-black.png',(30,30,31),(240,240,236),None)
