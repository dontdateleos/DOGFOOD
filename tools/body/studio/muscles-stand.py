# Muscles' body: the front figure whole, standing easy, in plain shorts (and her top), with each muscle's place on it
import numpy as np,struct,sys,os
from scipy.spatial import cKDTree
import scipy.sparse as sp, scipy.sparse.linalg as sl
from scipy.sparse.csgraph import connected_components as cc
ss=lambda a,b,v:(lambda t:t*t*(3-2*t))(np.clip((v-a)/(b-a),0,1))
AREAS='chest thoracic shoulders side_delts rear_delts biceps triceps forearms core lower_back neck quads_knees hamstrings glutes hips adductors calves ankles'.split()
def quadn(P,Q):
    f=np.cross(P[Q[:,2]]-P[Q[:,0]],P[Q[:,3]]-P[Q[:,1]]); n=np.zeros_like(P)
    for i in range(4):
        for k in range(3): n[:,k]+=np.bincount(Q[:,i],f[:,k],len(P))
    return n/(np.linalg.norm(n,axis=1)[:,None]+1e-12)
def graph(Q,m):
    e=np.concatenate([Q[:,[i,(i+1)%4]] for i in range(4)]); e=e[e[:,0]!=e[:,1]]; A=sp.csr_matrix((np.ones(len(e)*2),(np.r_[e[:,0],e[:,1]],np.r_[e[:,1],e[:,0]])),(m,m)); A.data[:]=1; return A
w=int(sys.argv[1]); k='mf'[w]
z0=np.load(f'mus/full{w}-0.npz'); z1=np.load(f'mus/full{w}-1.npz'); f=z1['P'].astype(float); Q1=z1['Q'].astype('i8'); n0=len(z0['P'])
R=np.stack([f[:,0],f[:,2],-f[:,1]],1); lo=R[:,1].min(); H=np.ptp(R[:,1]); R[:,1]-=lo; R/=H; R[:,0]-=(R[:,0].max()+R[:,0].min())/2
z=np.load(f'../vis/real/{k}.npz'); P3=z['P'].astype(float); T3=z['T']; keep=P3[T3][:,:,1].max(1)>.30; U=np.unique(T3[keep]); q=np.fromfile(f'ws{w}.pos','<f4').reshape(-1,3).astype(float)
d,j=cKDTree(P3[U]).query(R,k=1); D=(q-P3[U])[j]; D[R[:,1]<.31]=0; print('match',d[R[:,1]>.31].max())
m=len(R); G=graph(Q1,m); A=sp.diags(1/np.asarray(G.sum(1)).ravel())@G
# which skin is arm
ax=np.abs(R[:,0]); y=R[:,1]
for PIT in np.arange(.745,.64,-.004):
    low=np.where(y<PIT)[0]; lab=cc(G[low][:,low],directed=False)[1]; c=np.bincount(lab); big=[i for i in np.argsort(-c) if c[i]>300]
    if len(big)>=3: break
arm=np.zeros(m); print('armpit',PIT)
for i in big:
    v=low[lab==i]
    if abs(R[v,0].mean())>.06 and R[v,1].min()>.3: arm[v]=1
print('parts',[(c[i],R[low[lab==i]].mean(0).round(2).tolist()) for i in big])
up=y>=PIT; arm[up]=ss(.108,.135,ax[up]); hard=arm.copy()
for _ in range(40): arm=.5*arm+.5*(A@arm)
X=R+D*ss(.31,.36,y)[:,None]; X0=X.copy()
# the front of the hips, one plain surface: what is between the waist, the thighs' outsides and the legs is stretched across
leg=1-np.clip(hard*2,0,1); fr=(ax<.062)&(y>.395)&(y<.545)&(R[:,2]>-.012)&(leg>.5); I=np.where(fr)[0]; B=np.where(~fr)[0]
L=sp.identity(m,format='csr')-A; L2=(L@L) ; M=(L2+.02*L)[I]; S=sl.splu(M[:,I].tocsc()); X[I]=S.solve(-(M[:,B]@X[B]))
# ... and the shorts over it, hanging from the seat and the waist
wm=ss(.385,.43,y)*(1-ss(.555,.60,y))*leg
fb=np.maximum(ss(.35,.8,np.abs(quadn(R,Q1)[:,2])),0)*(ax<.085)
for _ in range(60): X+=.63*wm[:,None]*(A@X-X); X-=.66*wm[:,None]*(A@X-X)
for _ in range(90): D_=A@X-X; X+=.8*(wm*fb)[:,None]*D_
hem=.398; bw=.566; N=quadn(X,Q1)
for _ in range(20): N=A@N
N/=np.linalg.norm(N,axis=1)[:,None]; yy=X[:,1]; short=ss(hem-.0025,hem+.0025,yy)*(1-ss(bw-.0025,bw+.0025,yy))*leg; X+=N*(short*.003)[:,None]
# skin eased everywhere but the face, hands and feet: a mannequin's
ez=np.clip(1-ss(.84,.87,y),0,1)*ss(.06,.10,y)*(1-ss(.0,1.,hard)*(1-ss(.52,.56,y)))*(1-short)
for _ in range(10): X+=.7*ez[:,None]*(A@X-X)
wear=short.copy()
if w:  # her top
    u=np.abs(X[:,0]); neck=.764+.050*ss(.020,.062,u); neck=np.where(X[:,2]<.004,.800,neck); hole=np.interp(y,[.60,.69,.72,.745,.77,.80,.84],[.14,.14,.106,.093,.086,.083,.081]); e=np.where(u>.047,hole-u,np.minimum(neck-y,hole-u)); top=ss(-.002,.002,e)*ss(.640,.645,y)*(y<.86)*(1-np.clip(hard*2,0,1)*(y<.72)); wear=np.maximum(wear,top)
# legs under the hips
LG=float(os.environ.get('LEG','4.5' if w==0 else '2.5'))
for s in(1,-1):
    x=X[:,0]*s; lw=(1-ss(.40,.53,X[:,1]))*(1-np.clip(hard*2,0,1))*ss(0,.03,x); t=np.radians(LG)*lw; dx,dy=x-.058,X[:,1]-.50; nx=.058+dx*np.cos(t)+dy*np.sin(t); ny=.50-dx*np.sin(t)+dy*np.cos(t); X[:,0]=np.where(x>0,nx*s,X[:,0]); X[:,1]=np.where(x>0,ny,X[:,1])
# fingers together, as a hand hangs
for s in(1,-1):
    h_=np.where((hard>.5)&(R[:,0]*s>0)&(y<(.50 if w==0 else .505)))[0]; q_=X[h_]; top=q_[:,1].max(); c_=q_.mean(0); u_,_,v_=np.linalg.svd(q_-c_,full_matrices=False); al=v_[0]*(-np.sign(v_[0][1])); sd=v_[1]
    L_=(q_-c_)@al; lo_=L_.min(); t_=(L_-lo_)/np.ptp(L_); wd=(q_-c_)@sd; nn=np.cross(al,sd); nn*=np.sign(nn[0]*-s)
    for cut in np.arange(.40,.75,.02):   # where the fingers come apart
        f_=np.where(t_>cut)[0]; lb=cc(G[h_[f_]][:,h_[f_]],directed=False)[1]; n_=np.bincount(lb); ok_=[i for i in range(len(n_)) if n_[i]>40]
        if len(ok_)>=4: break
    mid=np.mean([wd[f_[lb==i]].mean() for i in ok_]); mv=np.zeros(m); kn=np.zeros(m)
    for i in ok_: v=f_[lb==i]; c0=wd[v][t_[v]<cut+.06].mean(); tp=ss(cut-.02,1.,t_[v]); mv[h_[v]]=-((wd[v].mean()-mid)*.34+(np.polyval(np.polyfit(t_[v],wd[v],1),t_[v])-c0)*.75*1.)*ss(cut-.02,cut+.22,t_[v])
    X[h_]+=np.outer(mv[h_],sd)+np.outer(ss(.35,1.,t_)*.014,nn)-np.outer(np.maximum(0,t_-.45)*np.ptp(L_)*.10,al); print('hand fingers',len(ok_),round(cut,2))
# arms easy at the sides, palms in
TH=float(os.environ.get('ARM','15.5' if w==0 else '14.5'))
for s in(1,-1):
    x=X[:,0]*s; t=np.radians(TH)*arm*(x>0); cx,cy=.112,.772; dx,dy=x-cx,X[:,1]-cy; nx=cx+dx*np.cos(t)+dy*np.sin(t); ny=cy-dx*np.sin(t)+dy*np.cos(t); X[:,0]=np.where(x>0,nx*s,X[:,0]); X[:,1]=np.where(x>0,ny,X[:,1])
aw=(ss(.02,.4,arm)*(1-ss(.8,1,arm)))[:,None]
for _ in range(12): X+=.6*aw*(A@X-X)
# where each muscle is, on the body as it was made
n=quadn(R,Q1); out=n[:,0]*np.sign(R[:,0]+1e-9); nz=n[:,2]; tr=1-np.clip(hard,0,1); front=ss(-.05,.35,nz); back=ss(-.05,.35,-nz); g=lambda a,b=0:np.exp(-(a*a+b*b)); Y=lambda c,r:(y-c)/r
def rnd(way,wide): d=abs(np.degrees(np.arctan2(out,nz))-way); d=np.where(d>180,360-d,d); return d/wide
sh=np.array([.120,.765]); el=np.array([.172,.640]); wr=np.array([.212,.530]); a1=(el-sh)/np.linalg.norm(el-sh); s1=(np.stack([ax,y],1)-sh)@a1; LU=np.linalg.norm(el-sh); a2=(wr-el)/np.linalg.norm(wr-el); s2=(np.stack([ax,y],1)-el)@a2
Z={'chest':tr*front*g((ax/.100)**2,Y(.737+ax*.14,.042)**2)*(1-.35*g(ax/.010)),'core':tr*front*g(ax/.062,Y(.612,.075)),'thoracic':tr*back*g(ax/(.056+.05*ss(.63,.74,y)),Y(.712,.085)),'lower_back':tr*back*g(ax/.06,Y(.585,.038)),
 'glutes':tr*back*g((ax/.092)**2,Y(.492,.045))*(1-.45*g(ax/.016)),'hips':tr*(ax>.04)*g(rnd(85,42),Y(.515,.038)),'quads_knees':tr*ss(.012,.035,ax)*g(rnd(12,62),Y(.372,.088)),'hamstrings':tr*g(rnd(180,58),Y(.365,.072)),'adductors':tr*g(rnd(-78,44),Y(.405,.045))*(y<.47),
 'calves':tr*g(rnd(180,66),Y(.205,.055)),'ankles':tr*g(0,Y(.045,.032)),'neck':tr*g(ax/.06,Y(.848,.026)),'biceps':hard*g(rnd(0,62),(s1-.62*LU)/.036),'triceps':hard*g(rnd(180,66),(s1-.58*LU)/.042),'forearms':hard*g(0,(s2-.038)/.032)}
for nme,way in(('shoulders',15),('side_delts',88),('rear_delts',165)): Z[nme]=g(np.maximum(0,rnd(way,46)))*g((ax-.128)/.034,Y(.762,.044))
AREAS=AREAS or sorted(Z); ZA=np.stack([Z[a] for a in AREAS]).clip(0,1)
for _ in range(3): ZA=(.5*ZA.T+.5*(A@ZA.T)).T
# numbered as the engine numbers one step of smoothing: corners, then edges, then faces
import json
E1=np.stack(G.nonzero(),1); ed={}
for a,b in E1[(E1[:,1]<n0)&(E1[:,0]>=n0)]: ed.setdefault(a,[]).append(b)
faces={}
for c4 in Q1:
    c_=[v for v in c4 if v<n0]; i=list(c4).index(c_[0]); fp=c4[(i+2)%4]; faces.setdefault(fp,[]).append((c4[i],c4[(i+1)%4],c4[(i+3)%4]))
base=[];fo=[];eid={};eo=[]
epair={tuple(sorted(v)):k_ for k_,v in ed.items()}
for fp,cs in faces.items():
    nxt={a:(b,e_) for a,b,e_ in cs}; s=cs[0][0]; loop=[s]
    while 1:
        p=[v for v in ed[nxt[loop[-1]][0]] if v!=loop[-1]][0]
        if p==s: break
        loop.append(p)
    if len(loop)==3: loop.append(loop[-1])
    assert len(loop)==4; base.append(loop); fo.append(fp)
for l in base:
    for i in range(4):
        a,b=sorted((l[i],l[(i+1)%4]))
        if (a,b) not in eid: eid[(a,b)]=len(eo); eo.append(epair[(a,b)] if a!=b else a)
order=np.r_[np.arange(n0),np.array(eo),np.array(fo)]; X=X[order]; base=np.array(base); print('points',n0,len(eo),len(fo),'unique',len(set(order.tolist())))
X[:,1]-=X[:,1].min(); X/=X[:,1].max(); X[:,2]-=X[:,2].mean(); print(X.min(0),X.max(0))
np.savez(f'mus/stand{w}.npz',X=X,base=base)
o=b'UTS2'+struct.pack('<III',n0,len(base),len(AREAS))+base.astype('<u2').tobytes()+struct.pack('<I',len(X))+np.rint(X/1.05*32767).astype('<i2').tobytes()+np.rint(wear[order].clip(0,1)*255).astype('u1').tobytes()+np.rint(ZA[:,order[:n0]]*255).astype('u1').tobytes()
open(f'mus/body-stand-{("male","female")[w]}.bin','wb').write(o); print(len(o))
