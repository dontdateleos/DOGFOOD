# Writes the bodies the app draws its exercise figures with (native/Engine/Sources/AppCore/Body reads them):
#   python3 app-mesh.py <out folder>   ->  body-male.bin, body-female.bin
# Little endian: "UTB1", then u32 counts (vertices, quads, bones), the bones (3 floats each: where the bone starts,
# at rest, in body heights), positions (3 floats), quads (4 u16), weights (4 bone numbers u8, 4 weights u8), wear (u8:
# 255 where the shorts and top are). Bones are in the order of BONES, which BodyMesh.swift repeats.
import sys,struct
from pose import *
BONES=['root','spine05','spine04','spine03','spine02','spine01','neck01','neck02','neck03','head']
for s in'LR':
    BONES+=[b+'.'+s for b in('clavicle','upperarm01','upperarm02','lowerarm01','lowerarm02','wrist','upperleg01','upperleg02','lowerleg01','lowerleg02','foot','toe2-1')]
    BONES+=[f'finger{f}-{q}.{s}' for f in(2,3,4,5) for q in(1,2,3)]
# points the pose needs that are not bones of their own
MARKS=['eye.L','eye.R','finger1-2.L','finger1-2.R']
def up(n):
    while n not in BONES:
        if n.startswith('toe'): return 'toe2-1'+n[-2:]
        if n.startswith('shoulder01'): return 'clavicle'+n[-2:]
        n=par.get(n)
        if n is None: return 'root'
    return n
def sphere(c,r=.0078,nu=16,nv=10):
    V=[c+r*np.array([np.sin(np.pi*j/nv)*np.cos(2*np.pi*i/nu),np.cos(np.pi*j/nv),np.sin(np.pi*j/nv)*np.sin(2*np.pi*i/nu)]) for j in range(nv+1) for i in range(nu)]
    return np.array(V),np.array([[j*nu+i,j*nu+(i+1)%nu,(j+1)*nu+(i+1)%nu,(j+1)*nu+i] for j in range(nv) for i in range(nu)])
for sex in('male','female'):
    R,Q,wear=body(sex);h=lambda b:R[m['joints'][b+'____head']].mean(0);n=len(Q)
    W=np.zeros((n,len(BONES)));ix=[BONES.index(up(x)) for x in names]
    ok=VID<n;np.add.at(W,(VID[ok],np.array(ix)[wB[ok]]),wV[ok])
    P=[Q];F=[F0];k=n
    for s in'LR':
        v,f=sphere(h('eye.'+s));P.append(v);F.append(f+k);k+=len(v)
    P=np.concatenate(P);F=np.concatenate(F);E=np.zeros((k-n,len(BONES)));E[:,BONES.index('head')]=1;W=np.concatenate([W,E]);wear=np.concatenate([wear,np.zeros(k-n)])
    # verts the body never uses would drag the bounds about
    o=np.argsort(-W,1)[:,:4];w=np.take_along_axis(W,o,1);w=w/w.sum(1,keepdims=True);q=np.floor(w*255+.5).astype(int);q[:,0]+=255-q.sum(1)
    J=np.array([h(b) for b in BONES+MARKS],'<f4')
    d=b'UTB1'+struct.pack('<III',len(P),len(F),len(J))+J.tobytes()+P.astype('<f4').tobytes()+F.astype('<u2').tobytes()+o.astype('u1').tobytes()+q.astype('u1').tobytes()+np.clip(wear*255,0,255).astype('u1').tobytes()
    open(f'{sys.argv[1]}/body-{sex}.bin','wb').write(d);print(sex,len(P),len(F),len(J),len(d),'dropped weight',(1-np.take_along_axis(W,o,1).sum(1)).max().round(3))
