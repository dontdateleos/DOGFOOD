K=dict(a=0,b=.7,c=1.2)
import mesh,json,numpy as np,sys
from mesh import *
def normals(P,F):
    n=np.zeros_like(P); a,b,c,d=(P[F[:,i]] for i in range(4)); f=np.cross(c-a,d-b)
    for i in range(4): np.add.at(n,F[:,i],f)
    return n/(np.linalg.norm(n,axis=1,keepdims=True)+1e-12)
def sculpt(Q,F,Jn,s):
    # clay pressed on where a trained body carries it; each lump follows the surface outward
    N=normals(Q,F); D=np.zeros(len(Q)); sh=Jn('upperarm01.L____head'); el=Jn('lowerarm01.L____head'); nk=Jn('neck01____head'); hd=Jn('head____head')
    P=Q*[1,1,1]; A=np.abs(Q[:,0]); M=np.stack([A,Q[:,1],Q[:,2]],1); sh=np.abs(sh)*[1,1,0]+[0,0,sh[2]]; el=np.abs(el)*[1,1,0]+[0,0,el[2]]
    def lump(c,r,a): 
        nonlocal D; D+=a*np.exp(-(((M-np.array(c))/np.array(r))**2).sum(1))
    if s.get('say'): print('sh',sh.round(3),'el',el.round(3),'nk',nk.round(3),'hd',hd.round(3))
    k=s['k']
    lump(sh+[.022,-.012,0],(.040,.042,.050),.017*k)                         # shoulder cap
    lump(sh+(el-sh)*.48+[0,0,.0],(.040,.060,.045),.011*k)                   # upper arm
    lump([.045,(sh[1]+nk[1])/2+.022,nk[2]-.012],(.045,.034,.040),.017*min(k,.8))    # trap
    lump([.028,(nk[1]+hd[1])/2,nk[2]-.005],(.035,.045,.050),.0085*k)        # neck
    lump([sh[0]*.72,sh[1]-.085,sh[2]-.020],(.050,.070,.045),.014*k)         # lat, upper back
    lump([.050,sh[1]-.030,.060],(.060,.040,.050),.007*k)                    # upper chest, a slab not a point
    out=Q+N*D[:,None]; t=np.clip((Q[:,1]-(hd[1]-.012))/.03,0,1); t=t*t*(3-2*t); c=np.array([0,hd[1]-.012,hd[2]]); z=1-.055*k
    return out*(1-t[:,None])+(c+(out-c)*z)*t[:,None]
def go(levels):
    out={}
    for n,(mus,ex) in levels.items():
        T0=dict(ex); mesh.X[mus]={}
        orig=mesh.target
        def build2():
            # add the extras before the arms turn: hook the averagemuscle pass
            done=[0]
            def tg(k):
                i,d=orig(k)
                if k.endswith('maxmuscle-averageweight') and not done[0]:
                    done[0]=1; I=[i];Dd=[d*mus]
                    for e,w in ex.items():
                        a,b=orig(e); I.append(a); Dd.append(b*w)
                    return np.concatenate(I),np.concatenate(Dd)/mus
                return i,d
            mesh.target=tg; r=mesh.build('male',mus); mesh.target=orig; return r
        P,F=build2(); y0=P[:13380,1].min(); H=P[:13380,1].max()-y0; Q0=(P-[0,y0,0])/H
        e=[J(Q0,f'eye.{s}____head').round(4).tolist() for s in 'LR']; g=F[(F<13380).all(1)]
        Q=smoothchest(Q0[:13380],g,8,None)
        if ex.get('k') or 1: Q=sculpt(Q,g,lambda q:J(Q0,q),dict(k=K[n],say=1)); hd=J(Q0,'head____head'); c=np.array([0,hd[1]-.012,hd[2]]); e=[(c+(np.array(v)-c)*(1-.055*K[n])).tolist() for v in e]
        out[n]=dict(**dict(zip('pf',(lambda p,f:(p.round(5).ravel().tolist(),f.ravel().tolist()))(*cc(*cc(Q,g))))),eye=e); print(n,Q.min(0),Q.max(0))
    json.dump(out,open('mesh.json','w'))
def lv(s,ch=0.):
    e={'neck/neck-scale-horiz-incr':.6*s,'neck/neck-scale-depth-incr':.55*s,'neck/neck-back-scale-depth-incr':.7*s,'torso/torso-muscle-dorsi-incr':.8*s,'torso/torso-vshape-incr':.5*s,'torso/torso-muscle-pectoral-decr':.55*s}
    for q in 'lr': e.update({f'armslegs/{q}-upperarm-shoulder-muscle-incr':.9*s,f'armslegs/{q}-upperarm-muscle-incr':.9*s,f'armslegs/{q}-upperarm-scale-depth-incr':.5*s,f'armslegs/{q}-upperarm-scale-horiz-incr':.35*s})
    return e
go({'a':(.62,{}),'b':(1.0,lv(.5)),'c':(1.1,lv(.9))})
