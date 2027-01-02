# the front figure's shape from the waist up, laid onto the standing mannequin
import numpy as np,sys
from scipy.spatial import cKDTree
from scipy.sparse import coo_matrix,diags
ss=lambda a,b,v:(lambda t:t*t*(3-2*t))(np.clip((v-a)/(b-a),0,1))
def vn(P,T):
    n=np.zeros_like(P); f=np.cross(P[T[:,1]]-P[T[:,0]],P[T[:,2]]-P[T[:,0]]); [np.add.at(n,T[:,i],f) for i in range(3)]; return n/(np.linalg.norm(n,axis=1)[:,None]+1e-12)
def quadn(P,Q):
    n=np.zeros_like(P); f=np.cross(P[Q[:,2]]-P[Q[:,0]],P[Q[:,3]]-P[Q[:,1]]); [np.add.at(n,Q[:,i],f) for i in range(4)]; return n/(np.linalg.norm(n,axis=1)[:,None]+1e-12)
def wrap(w,head=(.80,.86)):
    n='q' if w==0 else 'qb'
    P=np.fromfile(n+'.pos','<f4').reshape(-1,3).astype(float); T=np.fromfile(n+'.idx','<u4').reshape(-1,3).astype('i8')
    k=np.unique(np.round(P*1e5).astype(int),axis=0,return_index=True,return_inverse=True); P=P[k[1]]; T=k[2].ravel()[T]
    for s_ in(1,-1):
        x=P[:,0]*s_; w_=ss(.070,.135,x-(P[:,1]-.80)*.25)*ss(.55,.60,P[:,1]+x)*(x>0); t=np.radians(16)*w_; dx=x-.098; dy=P[:,1]-.808; P[:,0]=np.where(x>0,(.098+dx*np.cos(t)+dy*np.sin(t))*s_,P[:,0]); P[:,1]=np.where(x>0,.808-dx*np.sin(t)+dy*np.cos(t),P[:,1])
    P[:,2]-=.017 if w==0 else .024
    h=ss(.835,.885,P[:,1]); zc=.008; P[:,0]*=1+(head[0]-1)*h; P[:,2]=zc+(P[:,2]-zc)*(1+(head[1]-1)*h)
    if w==0:P[:,2]+=-.010*h
    else:P[:,2]+=-.016*h
    k_=ss(.795,.85,P[:,1]); P[:,2]-=k_*(.0105+.22*P[:,2])   # its neck, as far back as this body's
    N=vn(P,T)
    S=np.fromfile(f'mus/s{w}.pos','<f4').reshape(-1,3).astype(float); Q=np.fromfile(f'mus/s{w}.quad','<i4').reshape(-1,4); a0=np.fromfile(f'mus/s{w}.arm','<f4'); q0=np.fromfile(f'mus/s{w}.quad0','<u2').reshape(-1,4)
    m=len(S); e=np.concatenate([Q[:,[i,(i+1)%4]] for i in range(4)]); A=coo_matrix((np.ones(len(e)*2),(np.r_[e[:,0],e[:,1]],np.r_[e[:,1],e[:,0]])),(m,m)).tocsr(); A.data[:]=1; A=diags(1/np.maximum(A.sum(1).A1 if hasattr(A.sum(1),'A1') else np.asarray(A.sum(1)).ravel(),1))@A
    arm=np.zeros(m); arm[:len(a0)]=a0; known=np.zeros(m); known[:len(a0)]=1
    for _ in range(6): arm=np.where(np.arange(m)<len(a0),arm,(A@(arm*known))/np.maximum(A@known,1e-9)); known=np.where(A@known>0,1,known)
    nz=abs(quadn(S,Q)[:,2]); nz=(lambda v:[v:=.5*v+.5*(A@v) for _ in range(24)][-1])(nz); M=ss(.60,.72,S[:,1])*np.maximum(np.maximum(ss(.25,.90,nz),ss(.74,.81,S[:,1])),np.clip(arm*1.5,0,1))*(1-ss(.800,.868,S[:,1]))*(1-np.clip(arm*1.5,0,1)*(1-ss(.655,.80,S[:,1]))); X=S.copy()
    from scipy.sparse.csgraph import connected_components as cc
    E=np.concatenate([T[:,[0,1]],T[:,[1,2]]]); lo=P[:,1]<.735; E=E[lo[E].all(1)]; lab=cc(coo_matrix((np.ones(len(E)),(E[:,0],E[:,1])),(len(P),len(P))),directed=False)[1]; tr=np.bincount(lab[lo]).argmax(); ok=~lo|(lab==tr); print('arms out',(lo&(lab!=tr)).sum(),'trunk',(lo&(lab==tr)).sum()); P=P[ok]; N=N[ok]; tree=cKDTree(P); I=np.where(M>.001)[0]
    for it,sm in enumerate((40,25,15,8,5,3,2,1)):
        Nx=quadn(X,Q); d,j=tree.query(X[I],k=24); dot=np.einsum('ij,ikj->ik',Nx[I],N[j]); c=np.where(dot>.35,d,d+1); b=j[np.arange(len(I)),c.argmin(1)]
        bad=dot.max(1)<.35; t=P[b]-X[I]; t[bad]=0; pr=(t*N[b]).sum(1,keepdims=True)*N[b]; r=np.zeros_like(X); r[I]=(t if it<3 else pr)*(M[I,None]); far=np.linalg.norm(r,axis=1)>.035; r[far]*=.3
        for _ in range(sm): r=.5*r+.5*(A@r)
        X+=r*np.where(M>0,1,0)[:,None]
    # no kinks where it was laid on
    for _ in range(2): X=X+.4*((A@X)-X)*M[:,None]
    # its eyes closed: the sockets drawn smooth, a lid over each
    for sd in(1,-1):
        u=(X[:,0]*sd-.0195)/.0115; v=(X[:,1]-.9375)/.0095; r=np.hypot(u,v); fr=(X[:,2]>.005); o=np.where(fr&(r>1.0)&(r<1.45))[0]
        B=lambda I:np.stack([np.ones(len(I)),u[I],v[I],u[I]**2,u[I]*v[I],v[I]**2],1)
        for _ in range(3): c=np.linalg.lstsq(B(o),X[o,2],rcond=None)[0]; o=o[X[o,2]>B(o)@c-.0012]
        I=np.where(fr&(r<1.25))[0]; z=B(I)@c; k=1-ss(.85,1.25,r[I]); lid=.0022*np.exp(-(u[I]/.75)**2-((v[I]+.05)/.55)**2); X[I,2]+=(z+lid-X[I,2])*k
    return S,X,Q,M
if __name__=='__main__':
    for w in(0,1):
        S,X,Q,M=wrap(w); print(w,np.abs(X-S).max(),np.linalg.norm(X-S,axis=1)[M>.5].mean()); X.astype('<f4').tofile(f'mus/x{w}.pos'); 
