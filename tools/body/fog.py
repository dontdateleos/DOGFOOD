import numpy as np, sys
from PIL import Image
from scipy.ndimage import gaussian_filter as G, distance_transform_edt as D, binary_fill_holes as FH
# a body lit from behind, in fog: dark where it is thick, thinner toward its edges and its foot, a few hard catches of light
def nz(v): v=np.array(v,'f4'); return v/np.linalg.norm(v)
ss=lambda a,b,v:(lambda t:t*t*(3-2*t))(np.clip((v-a)/(b-a),0,1))
def bust(n,out,ink=(16,11,13)):
    N=np.asarray(Image.open(f'r-{n}-turn-n.png').convert('RGB'),'f4'); h=(N.sum(-1)>30).astype('f4'); N=N/127.5-1; H,W=h.shape
    R=150; op=(D(~(D(h>.5)>R))<=R).astype('f4'); y=np.linspace(0,1,H)[:,None]; xx=np.arange(W)[None]
    b=ss(.38,.46,y)*(1-ss(.60,.68,y))*ss(.44*W,.52*W,xx)
    NB=np.stack([G(N[...,i]*h,30)/np.maximum(G(h,30),1e-3) for i in range(3)],-1); N=N*(1-b[...,None])+NB*b[...,None]; h=np.clip(h*(1-b)+G(op,6)*b,0,1)
    def nrm(s): M=np.stack([G(N[...,i]*h,s)/np.maximum(G(h,s),1e-3) for i in range(3)],-1); return M/(np.linalg.norm(M,axis=-1,keepdims=True)+1e-6)
    A,S=nrm(1.6),nrm(9)
    B,C=nrm(26),nrm(5); C2=nrm(12)
    d=D(FH(h>.5)); t=ss(.23,.45,y)                                   # 0 the head, 1 the smoke
    thick=1-np.exp(-d/(10+95*t))                                  # light creeps in from the edge, further the lower it is
    dens=(1-t)+t*(.16+.50*thick)
    dens*=1-.10*ss(.12,.27,y)
    form=(C2-B)@nz([.25,.75,.45])                                 # hollows hold more smoke, crests less
    side=C2@nz([.62,.18,.55])
    dens*=1+t*np.clip(-.8*form,-.3,.26)+t*np.clip(.20-.42*side,-.2,.32)
    dens=np.clip(dens,0,1)
    dens*=1-ss(.40,1.02,y)
    al=dens*np.maximum(h,FH(h>.5)*ss(.3,.45,y))
    pyr=[G(al,s) for s in (1.2,3.5,8,14,24)]; q=np.clip((y-.24)/.62,0,1)*3.999; acc=0
    for i in range(5): acc=acc+pyr[i]*np.clip(1-np.abs(q-i),0,1)
    # light from behind and above: a hair of it along the skull, then catches where the form turns
    edge=np.exp(-((d-3.2)/2.6)**2)*(h>.5)
    up=np.clip(S@nz([-.35,.93,.05]),0,1); back=np.clip(S@nz([-.95,.15,.1]),0,1)
    rim=edge*(up**3*.95+back**4*.30)*(1-ss(.26,.40,y))
    sheen=np.clip(S@nz([-.55,.62,.55]),0,1)**18*.13+np.clip(S@nz([.86,.30,.42]),0,1)**26*.16
    crease=np.clip(((A-S)@nz([-.2,.9,.35]))*3.0,0,1)
    F2=nrm(3.5); eye=ss(.095,.105,y)*(1-ss(.125,.138,y)); face=np.clip(((F2-S)@nz([.1,.8,.5]))*2.2,0,1)*np.clip(F2@nz([.8,.35,.45]),0,1)**4*1.3*eye
    neck=np.clip(((C-B)@nz([-.25,.85,.45]))*3.4-.42,0,1)*ss(.29,.32,y)*(1-ss(.42,.50,y))*np.clip(d/30,0,1)
    hl=G(np.clip(rim+sheen*(1-.6*t)+face+G(neck,2.5)*.8,0,1),.9)*np.clip(h*1.0,0,1)*np.clip(1-ss(.42,.55,y),0,1)
    a=acc+(1-acc)*hl*.75; c=np.array(ink,'f4')*(1-hl[...,None])+np.array([252,250,253],'f4')*hl[...,None]
    im=Image.fromarray(np.dstack([np.clip(c,0,255),np.clip(a*255,0,255)]).astype('u1')); im.resize((1292,1292),Image.LANCZOS).save(out)
if __name__=='__main__': bust(sys.argv[1],f'fog-{sys.argv[1]}.png')
