from pack import *
h,a=load('base.pack'); th,t=load('targets.pack'); m=h['meta']; TT=th['meta']['targets']
def target(n):
    o,c,s=TT[n]; i=np.cumsum(t['idx'][o:o+c].astype('i8'))
    f=lambda k:np.cumsum((t[k+'lo'][o:o+c].astype('u2')|(t[k+'hi'][o:o+c].astype('u2')<<8)).view('<i2').astype('i8')).astype('i8').astype('<i2')*s
    return i,np.stack([f('x'),f('y'),f('z')],1)
bones=m['bones']; names=[b['name'] for b in bones]
def J(P,n): return P[m['joints'][n]].mean(0)
def rot(ax,an):
    ax=np.array(ax,'f8');ax/=np.linalg.norm(ax);K=np.array([[0,-ax[2],ax[1]],[ax[2],0,-ax[0]],[-ax[1],ax[0],0]]);return np.eye(3)+np.sin(an)*K+(1-np.cos(an))*K@K
def build(sex,mus,arm=38,elbow=8):
    P=a['positions'].reshape(-1,3).astype('f8').copy()
    for e in('african','asian','caucasian'):
        i,d=target(f'macrodetails/{e}-{sex}-young'); np.add.at(P,i,d/3)
    for k,w in(('averagemuscle',1-mus),('maxmuscle',mus)):
        i,d=target(f'macrodetails/universal-{sex}-young-{k}-averageweight'); np.add.at(P,i,d*w)
    # arms down: turn each upper arm (and all under it) about its shoulder
    kids={b['name']:b.get('parent') for b in bones}
    def under(b,r):
        while b: 
            if b==r: return True
            b=kids.get(b)
        return False
    wB,wO,wV=a['wBone'],a['wOff'],a['wVal']; vid=np.repeat(np.arange(len(P)),np.diff(wO))
    for s,sg in(('L',1),('R',-1)):
        for r,ax,an in((f'upperarm01.{s}',(0,0,1),-sg*arm),(f'lowerarm01.{s}',(0,0,1),sg*elbow*.6),(f'lowerarm01.{s}',(1,0,0),34)):
            c=J(P,f'{r}____head'); ids=[i for i,n in enumerate(names) if under(n,r)]
            w=np.zeros(len(P)); sel=np.isin(wB,ids); np.add.at(w,vid[sel],wV[sel]); R=rot(ax,np.radians(an)); Q=(P-c)@R.T+c; P=P+(Q-P)*w[:,None]
    F=a['faceVerts'].reshape(-1,4); body=a['regions']; return P,F

FLAT={};FL=.72
def smoothchest(Q,F,front,flat=None):
    # a fitted, featureless front: relax the chest between collarbone and ribs, eased in at the edges
    E=np.unique(np.sort(np.stack([F,np.roll(F,-1,1)],-1).reshape(-1,2),1),axis=0); E=E[E[:,0]!=E[:,1]]; n=len(Q)
    d=np.zeros(n); np.add.at(d,E.ravel(),1); P=Q.copy()
    ss=lambda a,b,v:(lambda t:t*t*(3-2*t))(np.clip((v-a)/(b-a),0,1))
    w=ss(.655,.70,Q[:,1])*(1-ss(.775,.815,Q[:,1]))*ss(-.005,.02,Q[:,2])*(1-ss(.075,.095,np.abs(Q[:,0])))
    if flat is not None:
        k=np.array([np.ptp(Q[:,0])/np.ptp(flat[:,0]),1,.95]); G=flat*k; nb=(w<.05)&(np.abs(Q[:,1]-.735)<.09)&(np.abs(Q[:,0])<.09)&(Q[:,2]>-.02)
        G=G+(Q[nb]-G[nb]).mean(0)*[0,1,1]; P=Q*(1-FL*w[:,None])+G*FL*w[:,None]
    for _ in range(front):
        S=np.zeros((n,3)); np.add.at(S,E[:,0],P[E[:,1]]); np.add.at(S,E[:,1],P[E[:,0]]); P+= (w*.6)[:,None]*(S/np.maximum(d,1)[:,None]-P)
    return P
def cc(P,F):
    n=len(P);fp=P[F].mean(1);E=np.sort(np.stack([F,np.roll(F,-1,1)],-1).reshape(-1,2),1);u,inv,cnt=np.unique(E,axis=0,return_inverse=True,return_counts=True);inv=inv.ravel()
    fs=np.zeros((len(u),3));np.add.at(fs,inv,np.repeat(fp,4,0));mid=P[u].mean(1);ep=np.where((cnt==2)[:,None],(P[u].sum(1)+fs)/4,mid)
    val=np.zeros(n);np.add.at(val,u.ravel(),1);R=np.zeros((n,3));np.add.at(R,u.ravel(),np.repeat(mid,2,0));R/=np.maximum(val,1)[:,None]
    fc=np.zeros(n);Q=np.zeros((n,3));np.add.at(fc,F.ravel(),1);np.add.at(Q,F.ravel(),np.repeat(fp,4,0));Q/=np.maximum(fc,1)[:,None]
    bd=np.zeros(n,bool);bd[u[cnt!=2].ravel()]=1;v=np.maximum(val,3)[:,None];V=np.where(bd[:,None],P,(Q+2*R+(v-3)*P)/v)
    e=inv.reshape(-1,4)+n;f=np.arange(len(F))+n+len(u);G=np.stack([F,e,np.repeat(f[:,None],4,1),np.roll(e,1,1)],-1).reshape(-1,4)
    return np.concatenate([V,ep,fp]),G
if __name__=='__main__':
    out={}
    for n,sex,mus in(('m','male',.62),('f','female',.45),):
        P,F=build(sex,mus); y0=P[:13380,1].min(); H=P[:13380,1].max()-y0; Q=(P-[0,y0,0])/H; Q=smoothchest(Q[:13380],F[(F<13380).all(1)],{'m':8,'f':14}[n],FLAT.get(n)); FLAT.setdefault('f',Q.copy())
        Q0=(P-[0,y0,0])/H; e=[J(Q0,f'eye.{s}____head').round(4).tolist() for s in 'LR']
        out[n]=dict(**dict(zip('pf',(lambda p,f:(p.round(5).ravel().tolist(),f.ravel().tolist()))(*cc(*cc(Q[:13380],F[(F<13380).all(1)]))))),eye=e); print(n,H,Q[:13380].min(0),Q[:13380].max(0),e)
        for k in('chest','x'): pass
    json.dump(out,open('mesh.json','w'))
