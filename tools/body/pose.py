import sys,json,math
from mesh import *
from mesh import load
import mesh;mesh.FL=.86
ARC=json.load(open('../../spec/figures.json'))['arc']
_l=dict(X=120,Y=240,u=-90,ha=-84,fx=239,fy=241,kx=180,ky=232,toe=0,tx=112,ty=246,fl=1);ARC['lie']=dict(a=_l,b=_l,eq=None)
Lsh,Lth,Lto,Lup,Lfo=58.,62.,68.,31.,29.
d2=lambda q:np.array([math.sin(math.radians(q)),-math.cos(math.radians(q))])
def ik2(a,b,l1,l2,hint=None):
    v=b-a;m=np.hypot(*v) or 1;d=min(m,l1+l2-.05);x=(l1*l1-l2*l2+d*d)/(2*d);h=math.sqrt(max(0,l1*l1-x*x));u=v/m;p=a+u*x
    k1=p+h*np.array([-u[1],u[0]]);k2=p-h*np.array([-u[1],u[0]])
    if hint is None: return k1 if k1[0]>k2[0] else k2
    return k1 if np.hypot(*(k1-hint))<np.hypot(*(k2-hint)) else k2
def joints(name,k):
    a=ARC[name]; A0,B0=a['a'],a['b']; p={q:A0[q]+(B0.get(q,A0[q])-A0[q])*k if isinstance(A0[q],(int,float)) else A0[q] for q in A0}; g=lambda q,d=0:p.get(q,d)
    j={}
    if p.get('fl'):
        H=np.array([p['X'],p['Y']],float);S=H+Lto*d2(p['u']);A=np.array([p['fx'],p['fy']],float);K=ik2(H,A,Lth,Lsh,np.array([p['kx'],p['ky']]));T=np.array([p['tx'],p['ty']],float)
        toe=A+([7,10] if g('toe')>.5 else [22,4]); ha=p.get('ha',max(-12,min(30,p['u']*.42+10)))
    else:
        A=np.array([120.,256+g('ay')]);K=A+Lsh*d2(p['s']);H=K+Lth*d2(p['t']);S=H+Lto*d2(p['u']);T=np.array([p['tx'],p['ty']]) if 'tx' in p else S+[p['hx'],p['hy']];toe=A+[22,4]; ha=max(-12,min(30,p['u']*.42+10))
        if 'rax' in p:
            j['A2']=np.array([p['rax']+4,p['ray']-13],float);j['K2']=ik2(H,j['A2'],Lth,Lsh,(H+j['A2'])/2+[14,40]);j['toe2']=j['A2']+[9,21]
    j.update(H=H,S=S,K=K,A=A,T=T,toe=toe,u=p['u'],ha=ha); return j,a
def arc(a,b):
    a=a/np.linalg.norm(a);b=b/np.linalg.norm(b);v=np.cross(a,b);s=np.linalg.norm(v);c=a@b
    return np.eye(3) if s<1e-8 else rot(v,math.atan2(s,c))
three=lambda v,x=0:np.array([x,-v[1],v[0]],float)
def rest(sex,mus):
    P=a['positions'].reshape(-1,3).astype('f8').copy()
    for e in('african','asian','caucasian'):
        i,d=target(f'macrodetails/{e}-{sex}-young'); np.add.at(P,i,d/3)
    for k,w in(('averagemuscle',1-mus),('maxmuscle',mus)):
        i,d=target(f'macrodetails/universal-{sex}-young-{k}-averageweight'); np.add.at(P,i,d*w)
    y0=P[:13380,1].min();return (P-[0,y0,0])/(P[:13380,1].max()-y0)
ss=lambda a,b,v:(lambda t:t*t*(3-2*t))(np.clip((v-a)/(b-a),0,1))
F0=a['faceVerts'].reshape(-1,4);F0=F0[(F0<13380).all(1)]
par={b['name']:b.get('parent') for b in bones}
def chainof(n):
    o=[]
    while n: o.append(n);n=par.get(n)
    return o
wB,wO,wV=a['wBone'],a['wOff'],a['wVal'];VID=np.repeat(np.arange(len(wO)-1),np.diff(wO))
def edges(F): 
    E=np.unique(np.sort(np.stack([F,np.roll(F,-1,1)],-1).reshape(-1,2),1),axis=0);return E[E[:,0]!=E[:,1]]
def relax(P,E,w,n):
    P=P.copy();N=len(P);d=np.zeros(N);np.add.at(d,E.ravel(),1);d=np.maximum(d,1)[:,None]
    for _ in range(n):
        S=np.zeros((N,3));np.add.at(S,E[:,0],P[E[:,1]]);np.add.at(S,E[:,1],P[E[:,0]]);P+=(w*.6)[:,None]*(S/d-P)
    return P
def normals(P,F):
    n=np.cross(P[F[:,2]]-P[F[:,0]],P[F[:,3]]-P[F[:,1]]);N=np.zeros_like(P)
    for i in range(4): np.add.at(N,F[:,i],n)
    return N/(np.linalg.norm(N,axis=1,keepdims=True)+1e-9)
def body(sex):
    R=rest(sex,{'male':.62,'female':.45}[sex]);Q=R[:13380].copy();E=edges(F0);X,Y,Z=Q.T;AX=np.abs(X);torso=1-ss(.125,.14,AX)*ss(.60,.62,Y)
    Q=smoothchest(Q,F0,10,None if sex=='male' else smoothchest(rest('male',.62)[:13380],F0,8))
    sh=ss(.375,.38,Y)*(1-ss(.575,.58,Y))*(AX<.15); cr=ss(.40,.44,Y)*(1-ss(.53,.56,Y))*(1-ss(.05,.075,AX))
    Q=relax(Q,E,cr,60);Q=relax(Q,E,sh*.8,10)
    top=np.zeros(13380)
    if sex=='female': top=ss(.665,.67,Y)*(1-ss(.80,.805,Y))*(AX<.115)
    wear=np.maximum(sh,top);
    
    if sex=='female':  # the front of the top as one plain curve
        q=(top>.5)&(Q[:,2]>.0)&(np.abs(Q[:,0])<.10);x_,y_=Q[:,0]/.1,(Q[:,1]-.735)/.07;B=np.stack([np.ones_like(x_),x_**2,y_,y_**2,x_**2*y_,x_**4],1);c_=np.linalg.lstsq(B[q],Q[q,2],rcond=None)[0]
        wz=ss(.655,.69,Q[:,1])*(1-ss(.775,.81,Q[:,1]))*(1-ss(.07,.10,np.abs(Q[:,0])))*ss(.0,.03,Q[:,2]);Q[:,2]+=(np.minimum(B@c_,Q[:,2]+.02)-Q[:,2])*wz
    Q=relax(Q,E,top,25);Q=Q+normals(Q,F0)*(wear*.0045+top*.004)[:,None]
    return R,Q,wear
def hand(J0,s):
    k=J0(f'finger2-1.{s}____head');l=J0(f'finger5-1.{s}____head');w=J0(f'wrist.{s}____head');return k,l,w
def pose(name,k,sex='male',grip=None,hands=None,stance=.075,muscles=(),lat_knee=.0,elbow=None):
    R0,Q,wear=body(sex);j,arc_=joints(name,k)
    J0=lambda n:R0[m['joints'][n]].mean(0)
    h=lambda b:J0(b+'____head')
    G={};O={}   # per-bone rotation and where its head goes
    u=j['u'];Ru=rot((1,0,0),math.radians(u));Rp=rot((1,0,0),math.radians(u*.92))
    hipR=(h('upperleg01.L')+h('upperleg01.R'))/2
    move={}     # bone -> (R, pivot0, pivot1)
    piv=hipR;pos=np.zeros(3)
    move['root']=(Rp,piv,pos)
    prev=(Rp,piv,pos);seq=['spine05','spine04','spine03','spine02','spine01']
    for i,b in enumerate(seq):
        c0=h(b);c1=prev[0]@(c0-prev[1])+prev[2];prev=(rot((1,0,0),math.radians(u*(.94+.02*i))),c0,c1);move[b]=prev
    sp=prev;hd=math.radians(j['ha'])
    for i,b in enumerate(['neck01','neck02','neck03','head']):
        c0=h(b);c1=prev[0]@(c0-prev[1])+prev[2];q=(i+1)/4;prev=(rot((1,0,0),math.radians(u)*(1-q)+hd*q),c0,c1);move[b]=prev
    for s,sg in(('L',1),('R',-1)):
        far=(s=='L')   # the far side takes the second leg
        K,A,toe=(j['K2'],j['A2'],j['toe2']) if ('A2' in j and far) else (j['K'],j['A'],j['toe'])
        hp0=h(f'upperleg01.{s}');hp1=Rp@(hp0-piv)+pos;k0=h(f'lowerleg01.{s}');an0=h(f'foot.{s}');to0=J0(f'toe2-1.{s}____head')
        out=stance*sg
        f=(K-j['H'])/Lth; dx=(out*(.55+lat_knee)-0)*1.0-0
        t=three(f,0);t=t/np.linalg.norm(t)*np.linalg.norm(k0-hp0);t[0]=(out-hp1[0])*.5+lat_knee*sg
        RT=arc(k0-hp0,t);k1=hp1+RT@(k0-hp0);c=three((A-K)/Lsh)*np.linalg.norm(an0-k0);c[0]=out-k1[0]
        RS=arc(RT@(an0-k0),c)@RT;RS=RS if True else 0;a1=k1+RS@(an0-k0)
        # the foot: flat along the floor (or on its toes), turned out a little
        fd=toe-A;pitch=math.radians(-78) if name=='lie' else math.atan2(fd[1]-4,fd[0]) if fd[0]>12 else math.radians(62);RF=rot((0,1,0),math.radians(9*sg))@rot((1,0,0),pitch)
        for b in(f'upperleg01.{s}',f'upperleg02.{s}'): move[b]=(RT,hp0,hp1)
        for b in(f'lowerleg01.{s}',f'lowerleg02.{s}'): move[b]=(RS,k0,k1)
        move[f'foot.{s}']=(RF,an0,a1)
        # arms
        cl=h(f'clavicle.{s}');Rcl=sp[0]
        sh0=h(f'upperarm01.{s}');sh1=sp[0]@(sh0-sp[1])+sp[2];e0=h(f'lowerarm01.{s}');w0=h(f'wrist.{s}');L1=np.linalg.norm(e0-sh0);L2=np.linalg.norm(w0-e0);sc=(L1+L2)/60
        lift=0
        off=(j['T']-j['S'])*sc
        if off[1]<-.12: lift=.022
        sh1=sh1+np.array([0,lift,0])
        gx=(grip if grip is not None else abs(sh1[0]))*sg
        T1=np.array([gx,sh1[1]-off[1],sh1[2]+off[0]])
        if hands: T1=np.array([gx,sh1[1],sh1[2]])+sp[0]@np.array([0,hands[1],hands[0]])
        v=T1-sh1;D=np.linalg.norm(v);DD=min(D,(L1+L2)*.995);v/=D;x=(L1*L1-L2*L2+DD*DD)/(2*DD);hh=math.sqrt(max(0,L1*L1-x*x))
        pole=np.array(elbow if elbow else ((.5,-.3,-1) if arc_.get('ep')=='back' else (.6,-1,-.25)));pole=pole*[sg,1,1];pole=pole-v*(pole@v);pole/=np.linalg.norm(pole)
        e1=sh1+v*x+pole*hh;w1=sh1+v*DD
        RU=arc(sp[0]@(e0-sh0),e1-sh1)@sp[0];RL=arc(RU@(w0-e0),w1-e1)@RU
        c1=sp[0]@(cl-sp[1])+sp[2];move[f'clavicle.{s}']=(arc(sp[0]@(sh0-cl),sh1-c1)@sp[0],cl,c1);move[f'shoulder01.{s}']=move[f'clavicle.{s}']
        for b in(f'upperarm01.{s}',f'upperarm02.{s}'): move[b]=(RU,sh0,sh1)
        for b in(f'lowerarm01.{s}',f'lowerarm02.{s}'): move[b]=(RL,e0,e1)
        flat=name in('pushup','plank','quad')
        ix,li,wr=hand(J0,s);pn=np.cross(ix-wr,li-wr)*sg;pn/=np.linalg.norm(pn)  # palm or back normal
        RH=RL
        if flat: # palm on the floor, fingers forward
            fw=(ix+li)/2-wr;fw/=np.linalg.norm(fw);cr=np.cross(fw,pn);B0=np.stack([fw,pn,cr],1);best=None
            for q in(1,-1):
                f1=np.array([0,0,1.]);n1=np.array([0,q,0.]);B1=np.stack([f1,n1,np.cross(f1,n1)],1);RR=B1@B0.T
                if (RR@(ix-li))[0]*sg<0: best=RR
            RH=best if best is not None else RL
        move[f'wrist.{s}']=(RH,w0,w1)
        if not flat:
            fw=(ix+li)/2-wr;fw/=np.linalg.norm(fw);ax=np.cross(fw,pn)
            th=J0(f'finger1-2.{s}____head')-wr;cs=1 if (rot(ax,.3)@fw-fw)@(th-fw*(th@fw))>0 else -1
            for fi in range(2,6):
                pr=(RH,w0,w1);ang=0
                for q in(1,2,3):
                    b=f'finger{fi}-{q}.{s}';c0=h(b);c1=pr[0]@(c0-pr[1])+pr[2];ang+=[62,75,45][q-1];pr=(RH@rot(ax,cs*math.radians(ang)),c0,c1);move[b]=pr
    out=np.zeros_like(Q);tw=np.zeros(len(Q));res={}
    for i,n in enumerate(names):
        for q in chainof(n):
            if q in move: res[i]=move[q];break
        else: res[i]=move['root']
    for i,(Rr,c0,c1) in res.items():
        sel=(wB==i)&(VID<13380)
        if sel.any(): v=VID[sel];w=wV[sel][:,None];np.add.at(out,v,w*((Q[v]-c0)@Rr.T+c1));np.add.at(tw,v,wV[sel])
    out/=tw[:,None]
    # joints crease when bent hard: ease them
    E=edges(F0);st=np.linalg.norm(out[E[:,0]]-out[E[:,1]],axis=1)/(np.linalg.norm(Q[E[:,0]]-Q[E[:,1]],axis=1)+1e-9);cr=np.zeros(len(Q));np.maximum.at(cr,E.ravel(),np.repeat(np.abs(np.log(np.clip(st,.2,5))),2));cr=ss(.25,.7,cr)*(Q[:,1]<.86)*(np.abs(Q[:,0])<.36)
    for _ in range(3):
        a_=np.zeros(len(Q));dg=np.zeros(len(Q));np.add.at(a_,E[:,0],cr[E[:,1]]);np.add.at(a_,E[:,1],cr[E[:,0]]);np.add.at(dg,E.ravel(),1);cr=np.maximum(cr*.7,a_/np.maximum(dg,1))
    out=relax(out,E,cr,10)
    wrists=[move[f'wrist.{s}'][2]+(move[f'wrist.{s}'][0]@((hand(J0,s)[0]+hand(J0,s)[1])/2-hand(J0,s)[2]))*.95 for s in'LR']
    eyes=[]
    for s in'LR': e=J0(f'eye.{s}____head');Rr,c0,c1=move['head'];eyes.append(Rr@(e-c0)+c1)
    # what works, by place on the resting body
    X,Y,Z=Q.T;AX=np.abs(X);bump=lambda x,c,w:np.exp(-((x-c)/w)**2);armw=np.zeros(len(Q))
    for i,n in enumerate(names):
        if 'arm' in n: s_=(wB==i)&(VID<13380);np.add.at(armw,VID[s_],wV[s_])
    N0=normals(Q,F0);leg=(Y<.5)&(AX<.16)
    L=dict(quads=leg*bump(Y,.39,.095)*ss(-.1,.5,N0[:,2]),glutes=bump(Y,.515,.05)*ss(.1,.6,-N0[:,2])*(AX<.13)*(1-armw),hams=leg*bump(Y,.40,.08)*ss(0,.6,-N0[:,2]),
     back=bump(Y,.71,.095)*ss(-.25,.35,-N0[:,2])*(1-armw),low=bump(Y,.60,.05)*ss(0,.5,-N0[:,2])*bump(AX,0,.05),chest=bump(Y,.735,.05)*ss(.1,.6,N0[:,2])*(1-armw)*(AX<.13),
     shoulders=np.exp(-(((AX-.142)/.045)**2+((Y-.79)/.05)**2)),triceps=armw*bump(AX,.19,.05)*ss(-.2,.5,-N0[:,2]),core=bump(Y,.62,.07)*ss(.1,.6,N0[:,2])*(1-armw)*(AX<.1))
    gl=np.zeros(len(Q))
    for n,w in muscles: gl=np.maximum(gl,L[n]*w)
    lo=out[:,1].min();out[:,1]-=lo;wr=[w-[0,lo,0] for w in wrists];ey=[e-[0,lo,0] for e in eyes]
    c=np.concatenate([out,gl[:,None],wear[:,None]],1)
    def sub(C,F):
        V,G=cc(C[:,:3],F);A3,_=cc(np.concatenate([C[:,3:],C[:,3:4]],1),F);return np.concatenate([V,A3[:,:2]],1),G
    C,F=sub(c,F0);C,F=sub(C,F)
    return dict(p=C[:,:3].round(5).ravel().tolist(),a=C[:,3:].round(3).ravel().tolist(),f=F.ravel().tolist(),eye=[e.round(4).tolist() for e in ey],hands=[w.round(4).tolist() for w in wr])
