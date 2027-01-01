import numpy as np, sys
from PIL import Image
from scipy.ndimage import gaussian_filter as G, distance_transform_edt as D
def nz(v): v=np.array(v,'f4'); return v/np.linalg.norm(v)
ss=lambda a,b,v:(lambda t:t*t*(3-2*t))(np.clip((v-a)/(b-a),0,1))
def curve(H,W,pts,w0,w1,soft,gain,n=140):
    # a lick of light along a curve: sharp on one side, trailing off on the other, tapering at both ends
    p=np.array(pts,'f4'); out=np.zeros((H,W),'f4'); yy,xx=np.mgrid[0:H,0:W].astype('f4')
    x0,y0=p.min(0)-soft*4-4; x1,y1=p.max(0)+soft*4+4; sl=np.s_[int(y0):int(y1),int(x0):int(x1)]; X,Y=xx[sl],yy[sl]; o=out[sl]
    for i in range(n):
        u=i/(n-1); a,b,c,e=(1-u)**3,3*u*(1-u)**2,3*u*u*(1-u),u**3; q=a*p[0]+b*p[1]+c*p[2]+e*p[3]
        g=3*((1-u)**2*(p[1]-p[0])+2*u*(1-u)*(p[2]-p[1])+u*u*(p[3]-p[2])); g/=np.hypot(*g)+1e-6
        dx,dy=X-q[0],Y-q[1]; al=dx*g[0]+dy*g[1]; ac=-dx*g[1]+dy*g[0]; ta=np.sin(np.pi*u)**.8; w=w0+(w1-w0)*u
        v=np.where(ac>0,np.exp(-(ac/w)**2),np.exp(-(ac/soft)**2)*.75)*np.exp(-(al/4)**2)*ta; np.maximum(o,v,out=o)
    return out*gain
def stroke(who,H,W,dx=0):
    return sum(curve(H,W,[(x+dx,y) for x,y in a[0]],*a[1:]) for a in STROKES.get(who,[]))
NOSE={'m':1012}
STROKES={'m':[([(680,246),(702,312),(746,312),(768,430)],2.5,5,17,.36),([(784,224),(773,256),(786,292),(818,304)],1.8,2.2,7,.24),([(973,212),(964,226),(963,240),(969,256)],2,2.5,6,.62)]}
import face as F
def bust(who,out,dark=(15,11,13),light=(229,226,231)):
    A=np.asarray(Image.open(F.TAG+'-prof.png').convert('RGB'),'f4'); h=(A.sum(-1)>30).astype('f4'); N=A/127.5-1; GB=globals(); H,W=h.shape; h0=h.copy()
    DX=np.where(h[100:300].any(0))[0].max()-NOSE[who]; y=np.linspace(0,1,H)[:,None]; xx=np.arange(W)[None]
    if who=='m':
        # one calm outline: the notch behind the shoulder filled, the chest's far edge rounded off, the cleft and the seam under the arm gone; shoulder, collarbone and chest kept
        rows=np.arange(H); L=np.argmax(h>.5,1).astype('f4'); Rr=(W-1-np.argmax(h[:,::-1]>.5,1)).astype('f4')
        a0,a1=int(.352*H),int(.60*H); pts=[a0]                    # the back, drawn half way to a taut string from nape to upper arm
        while pts[-1]<a1:
            r0=pts[-1]; c=np.arange(r0+1,a1+1); pts.append(int(c[np.argmin((L[c]-L[r0])/(c-r0))]))
        T=L.copy(); T[a0:a1+1]=np.interp(rows[a0:a1+1],pts,L[pts]); L=np.where((rows>a0)&(rows<a1),G(L*.3+T*.7,7),L)
        sh=Rr[int(.425*H):int(.44*H)].max(); q=np.minimum(Rr,sh+30*(1-np.exp(-np.maximum(Rr-sh,0)/30)))      # the far chest, held in
        k0=int(.525*H); q[k0:]=q[k0]-(rows[k0:]-k0)*.10; q2=G(q,26); w=ss(.385,.43,rows/H); Rr=Rr*(1-w)+q2*w
        X=np.arange(W)[None]; c=np.clip(X-L[:,None]+.5,0,1)*np.clip(Rr[:,None]-X+.5,0,1); w=ss(.35,.352,y); h=h*(1-w)+c*w
        fill=lambda s:np.stack([G(N[...,i]*h0,s)/np.maximum(G(h0,s),1e-3) for i in range(3)],-1)
        N1,N2=fill(11),fill(24); b=ss(.29,.36,y)[...,None]; e=ss(.40,.52,y)[...,None]; N=np.where(h0[...,None]>.5,N,N1); N=N*(1-b)+(N1*(1-e)+N2*e)*b
    def nrm(s): M=np.stack([G(N[...,i]*h,s)/np.maximum(G(h,s),1e-3) for i in range(3)],-1); return M/(np.linalg.norm(M,axis=-1,keepdims=True)+1e-6)
    N=nrm(1.5); F2,S,B=nrm(3),nrm(9),nrm(16)
    t=np.clip((y-.30)/.54,0,1); d=D(h0>.5)
    diff=np.clip(N@nz([-.4,.8,.45]),0,1); fres=np.clip(1-N[...,2],0,1)
    # THE HEAD: almost black. Light comes over the back of the skull: a hair of it on the edge, a slow sheen under that,
    # then only what turns to catch it: the rim of the ear, the brow and cheek, the cord of the neck.
    up=np.clip(S@nz([-.50,.86,.05]),0,1); back=np.clip(S@nz([-.98,.05,.15]),0,1)
    pol=lambda c,w:np.exp(-((d-c)/w)**2)
    crown=pol(13,5)*up**4*.34+pol(2,1.6)*up**3*.18+pol(30,26)*up**3*.10          # polish, just inside the edge
    rear=pol(9,7)*back**3*.26+pol(34,30)*back**2*.07
    brow=np.clip(S@nz([.70,.42,.58]),0,1)**22*.10
    dr=F.ROT-1.33; k=F.tone(who)+np.exp(-(dr/.45)**2-(F.PITCH/.12)**2)*curve(H,W,[(x+.055*dr*H/1.02,y) for x,y in STROKES['m'][0][0]],*STROKES['m'][0][1:])
    k=np.clip(k,0,1)
    m=np.clip(.40+.42*diff**1.5+.55*fres**1.6,0,1)               # the body: as it was
    a=np.clip(t*1.45,0,1); a=a*a*(3-2*a)
    kb=np.clip(.03+.10*diff+.42*(np.clip(N@nz([-.7,.55,.45]),0,1)**14*.55+np.clip(N@nz([.75,.35,.35]),0,1)**22*.35)+.10*fres**3,0,1)
    j=ss(.25,.33,y); k=k*(1-j)+kb*j
    tone=k*(1-a)+m*a; dk,l=np.array(dark,'f4'),np.array(light,'f4'); rgb=dk*(1-tone[...,None])+l*tone[...,None]
    acc=np.zeros((H,W,4),'f4'); pm=np.dstack([rgb*h[...,None],h]); lv=[1,5,12,24,40]; bl=[G(pm,(s,s,0)) for s in lv]; q=np.clip((y-.26)/.55,0,1)*(len(lv)-1.001)
    for i in range(len(lv)-1): acc+=bl[i]*np.clip(1-np.abs(q-i),0,1)[...,None]
    acc+=bl[-1]*np.clip(q-(len(lv)-2),0,1)[...,None]
    al=acc[...,3:]; c=acc[...,:3]/np.maximum(al,1e-3); al=al*(1-np.clip((y-.40)/.55,0,1)**1.15)[...,None]
    Image.fromarray(np.dstack([np.clip(c,0,255),np.clip(al*255,0,255)]).astype('u1')).save(out)
if __name__=='__main__': bust(sys.argv[1],f'head-{sys.argv[1]}.png')
