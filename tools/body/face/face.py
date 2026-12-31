import numpy as np,sys
from PIL import Image
from scipy.ndimage import gaussian_filter as G, distance_transform_edt as D
nz=lambda v:np.array(v,'f4')/np.linalg.norm(v)
ss=lambda a,b,v:(lambda t:t*t*(3-2*t))(np.clip((v-a)/(b-a),0,1))
def face(A,u,eye=None,gloss=1.0):
    """tone 0..1 of the head from its normals; u = pixels per 1/1500 of the head picture"""
    h=(A.sum(-1)>30).astype('f4'); N=A/127.5-1
    def nrm(s): M=np.stack([G(N[...,i]*h,s)/np.maximum(G(h,s),1e-3) for i in range(3)],-1); return M/(np.linalg.norm(M,axis=-1,keepdims=True)+1e-6)
    f,m,b=nrm(1.2*u),nrm(6*u),nrm(20*u); d=D(h>.5)/u
    cur=lambda M,s:(np.gradient(M[...,0],axis=1)-np.gradient(M[...,1],axis=0))*s*u   # + stands out, - folds in
    c1=np.clip(cur(f,9),-1,1); c2=np.clip(cur(m,16),-1,1)
    up=np.clip(b@nz([-.50,.86,.05]),0,1); back=np.clip(b@nz([-.98,.05,.15]),0,1)
    pol=lambda c,w:np.exp(-((d-c)/w)**2)
    k=.020+pol(22,9)*up**4*.34+pol(4,3)*up**3*.18+pol(55,48)*up**3*.10+pol(16,13)*back**3*.26+pol(60,54)*back**2*.07
    fr=np.clip(m@nz([.72,.50,.48]),0,1); ff=np.clip(f@nz([.72,.50,.48]),0,1)
    soft=.19*fr**5+.15*ff**14                         # a slow light from in front and above
    k+=soft*(1+1.2*np.clip(c2,-.8,1))*(1-.8*np.clip(-c1,0,1))
    k+=.055*np.clip(c1,0,1)*(ff**2+.25)                # rims: ear, lids, wing of the nose, lips
    k-=.05*np.clip(-c1,0,1)
    if eye:                                            # the closed lid catches the light, in the dark under the brow
        yy,xx=np.mgrid[0:h.shape[0],0:h.shape[1]].astype('f4'); x,y,r=eye; w=np.exp(-(((xx-x)/r)**2+((yy-y)/r)**2)**2)
        so=np.exp(-(((xx-x)/(r*2.6))**2+((yy-y)/(r*2.2))**2)); k*=1-.45*so*(1-w)
        k+=gloss*w*(1-ss(y+.05*r,y+.55*r,yy))*(1-ss(x+.25*r,x+.7*r,xx))*np.clip(f@nz([.66,.42,.62]),0,1)**26
    return np.clip(k,0,1)*np.clip(d/3,0,1),h

EYES={'m':(.0767,.9345),'f':(.0761,.936)}
def tone(who,gloss=1.0):
    """the head of <who>-face.png, drawn at twice the size, as tone at the figure's own size"""
    from scipy.ndimage import binary_fill_holes
    A=np.asarray(Image.open(who+'-face.png').convert('RGB'),'f4'); H,W=A.shape[:2]; q=int(H*.40); pm=H/.56; e=EYES[who]
    k,h=face(A[:q],pm/6788,(W/2+e[0]*pm,(1.02-e[1])*pm,.0085*pm),gloss); o=np.zeros((H,W),'f4'); o[:q]=k
    return o.reshape(H//2,2,W//2,2).mean((1,3))
