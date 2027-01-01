import numpy as np,sys,os
ROT=float(os.environ.get('ROT','1.33'))
PITCH=float(os.environ.get('PITCH','0'))
TAG=os.environ.get('TAG','m')
WHO=os.environ.get('WHO','m')
EYE=float(np.cos(ROT+(.0734 if WHO=='f' else 0)-.59)/np.cos(.74))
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
    jaw=np.clip(m@nz([.42,-.42,.80]),0,1)**9*(np.clip(f@nz([.3,-.75,.58]),0,1)**2+.35); k+=.10*jaw*(1+.8*np.clip(c2,-.8,1))   # and a little back up from below, along the jaw
    if eye:                                            # the closed lid catches the light, in the dark under the brow
        yy,xx=np.mgrid[0:h.shape[0],0:h.shape[1]].astype('f4'); x,y,r=eye; w=np.exp(-(((xx-x)/r)**2+((yy-y)/r)**2)**2)
        so=np.exp(-(((xx-x)/(r*2.6))**2+((yy-y)/(r*2.2))**2)); k*=1-.45*so*(1-w)
        k+=gloss*w*(1-ss(y+.05*r,y+.55*r,yy))*(1-ss(x+.25*r,x+.7*r,xx))*np.clip(f@nz([.66,.42,.62]),0,1)**26
    return np.clip(k,0,1)*np.clip(d/3,0,1),h


def where(who):
    """the eye nearest us in the profile picture: across and up in metres, and its size"""
    import json
    if who=='m': E=json.load(open('m.json')); e=max(E,key=lambda e:-e[0]) ; r,rot,tw,z0,a,b=e[3],ROT,.19,-.01,.825,.075
    else: e=min(json.load(open('mesh.json'))['f']['eye'],key=lambda e:e[0]); r,rot,tw,z0,a,b=.0078,ROT,.2356,-.012,.815,.085
    q=float(np.clip((e[1]-a)/b,0,1)); q=q*q*(3-2*q)*tw; x,z=e[0],e[2]-z0; X,Z=x*np.cos(q)+z*np.sin(q),z*np.cos(q)-x*np.sin(q)+z0
    dp=Z*np.cos(rot)-X*np.sin(rot); yy=.80+(e[1]-.80)*np.cos(PITCH)-dp*np.sin(PITCH)
    return X*np.cos(rot)+Z*np.sin(rot)+(.34*r if who=='f' else 0),yy,r
# in eye sizes from its middle, right and down: outer corner, two pulls, the front of the lid
LASH={'m':((-.92,.10),(-.45,.48),(.25,.80),(.86,.62)),'f':((-.80,.05),(-.40,.42),(.20,.66),(.74,.50))}
def bez(p,n=160): t=np.linspace(0,1,n)[:,None]; p=np.array(p,float); return (1-t)**3*p[0]+3*t*(1-t)**2*p[1]+3*t*t*(1-t)*p[2]+t**3*p[3]
def shut(A,who,cx,cy,R):
    """the lids closed, in the picture of the surface: what the open eye was is taken from the skin round it, then one soft dome down to the lash line"""
    y0,y1,x0,x1=int(cy-3*R),int(cy+3*R),int(cx-3*R),min(int(cx+3*R),A.shape[1]); S=A[y0:y1,x0:x1].copy(); h=(S.sum(-1)>30).astype('f4'); N=S/127.5-1
    yy,xx=np.mgrid[y0:y1,x0:x1].astype('f4'); u,v=(xx-cx)/(R*max(EYE,.3)),(yy-cy)/R
    hole=(((u-.02)/1.32)**2+((v-.02)/1.12)**2)<1
    src=h*(~hole); acc=np.zeros_like(N); wt=np.zeros_like(h)
    for s,g in((.22,1),(.45,.08),(.9,.004)):
        w=G(src,s*R); acc+=np.stack([G(N[...,i]*src,s*R) for i in range(3)],-1)*g; wt+=w*g
    fill=acc/np.maximum(wt,1e-6)[...,None]; soft=np.clip(1-G((~hole).astype('f4'),.09*R)*1.0,0,1)[...,None]; N=N*(1-soft)+fill*soft
    L=bez(LASH[who]); lv=np.interp(u,L[:,0],L[:,1]); fx=L[-1,0]+.16
    dx,dy=u/1.25,(v-.02)/1.2; nz_=np.sqrt(np.clip(1-dx*dx-dy*dy,.05,1)); dome=np.stack([dx,-dy,nz_],-1); dome/=np.linalg.norm(dome,axis=-1,keepdims=True)
    m=ss(-.95,-.15,v)*(1-ss(lv-.03,lv+.03,v))*ss(L[0,0]-.05,L[0,0]+.75,u)*(1-ss(fx-.22,fx+.10,u)); m=m[...,None]*.9
    N=N*(1-m)+dome*m; N/=np.linalg.norm(N,axis=-1,keepdims=True)+1e-6
    B=A.copy(); B[y0:y1,x0:x1]=np.where(h[...,None]>.5,(N+1)*127.5,S); return B
def lash(k,who,cx,cy,R):
    H,W=k.shape; yy,xx=np.mgrid[0:H,0:W].astype('f4'); u,v=(xx-cx)/(R*max(EYE,.3)),(yy-cy)/R; b=(abs(u)<2)&(abs(v)<2); U,V=u[b],v[b]; L=bez(LASH[who],90); t=np.linspace(0,1,90)
    d2=(U[:,None]-L[None,:,0])**2+(V[:,None]-L[None,:,1])**2; j=d2.argmin(1); d=np.sqrt(d2[np.arange(len(j)),j]); w=(.035+.075*np.sin(np.pi*np.clip(t[j]*.75+.12,0,1)))
    below=V-L[j,1]; line=np.exp(-(d/w)**2)*ss(0,.06,t[j]+.02)
    q=k[b]; q=q*(1-.93*line); q+=.045*np.exp(-((below-.17)/.07)**2)*np.sin(np.pi*t[j])*(d<.35)      # and the thin light on the lower lid
    k=k.copy(); k[b]=q; return k
def closed(A,who,pm,left,top,gloss=.30):
    X,Y,r=where(who); cx,cy,R=(X-left)*pm,(top-Y)*pm,r*pm
    if EYE<.42: return face(A,pm/6788)
    k,h=face(shut(A,who,cx,cy,R),pm/6788,(cx+.35*R,cy-.12*R,.95*R),gloss); return lash(k,who,cx,cy,R),h
def tone(who):
    A=np.asarray(Image.open(TAG+'-face.png').convert('RGB'),'f4'); H,W=A.shape[:2]; q=int(H*.42); pm=H/.56
    k,h=closed(A[:q],who,pm,-W/2/pm,1.02); o=np.zeros((H,W),'f4'); o[:q]=k
    return o.reshape(H//2,2,W//2,2).mean((1,3))
