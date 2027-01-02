import bpy,sys,json,numpy as np,math
from mathutils import Vector
a=json.loads(sys.argv[1]); g=lambda k,d:a.get(k,d)
bpy.ops.wm.read_factory_settings(use_empty=True); sc=bpy.context.scene
n=g('mesh','raw'); P=np.fromfile(n+'.pos','<f4').reshape(-1,3); T=np.fromfile(n+'.idx','<u4').reshape(-1,3).astype('i4')
RAW=P.copy(); k=np.unique(np.round(P*1e5).astype(int),axis=0,return_index=True,return_inverse=True); P=P[k[1]]; MAP=k[2].ravel(); T=MAP[T]
ss=lambda a,b,v:(lambda t:t*t*(3-2*t))(np.clip((v-a)/(b-a),0,1)); P=P.astype(float)
for s_ in(1,-1):
    x=P[:,0]*s_; w_=ss(.070,.135,x-(P[:,1]-.80)*.25)*ss(.55,.60,P[:,1]+x)*(x>0); t=np.radians(g('arm',16))*w_; dx=x-.098; dy=P[:,1]-.808; P[:,0]=np.where(x>0,(.098+dx*np.cos(t)+dy*np.sin(t))*s_,P[:,0]); P[:,1]=np.where(x>0,.808-dx*np.sin(t)+dy*np.cos(t),P[:,1])
P0=P.copy(); R=g('yaw',1.02); yw=lambda Q:np.stack([Q[:,0]*np.cos(R)+Q[:,2]*np.sin(R),Q[:,1],Q[:,2]*np.cos(R)-Q[:,0]*np.sin(R)],1)
P=yw(P)
V=np.stack([P[:,0],-P[:,2],P[:,1]],1)*10
me=bpy.data.meshes.new('b'); me.from_pydata(V.tolist(),[],T.tolist()); me.validate(); me.shade_smooth(); o=bpy.data.objects.new('b',me); sc.collection.objects.link(o)
def mat(name,col,rough,sss=0,spec=.5,bump=0,coat=0):
    m=bpy.data.materials.new(name); m.use_nodes=True; nt=m.node_tree; b=next(x for x in nt.nodes if x.type=='BSDF_PRINCIPLED')
    b.inputs['Base Color'].default_value=(*col,1); b.inputs['Roughness'].default_value=rough; b.inputs['Subsurface Weight'].default_value=sss; b.inputs['Subsurface Radius'].default_value=(.12,.04,.02); b.inputs['Subsurface Scale'].default_value=1; b.inputs['Specular IOR Level'].default_value=spec; b.inputs['Coat Weight'].default_value=coat; b.inputs['Coat Roughness'].default_value=g('crough',.25)
    if bump:
        N=nt.nodes.new; lk=nt.links.new; c=N('ShaderNodeTexCoord')
        def nz(sc_,det=6): q=N('ShaderNodeTexNoise'); q.inputs['Scale'].default_value=sc_; q.inputs['Detail'].default_value=det; q.inputs['Roughness'].default_value=.6; lk(c.outputs['Object'],q.inputs['Vector']); return q.outputs[0]
        def vo(sc_): q=N('ShaderNodeTexVoronoi'); q.inputs['Scale'].default_value=sc_; lk(c.outputs['Object'],q.inputs['Vector']); return q.outputs['Distance']
        prev=None
        for src,st,di in((nz(7,3),bump*.9,.030),(nz(24,6),bump,.010),(vo(g('pore',60)),bump*1.1,.006),(vo(g('pore',60)*2.3),bump*.8,.003)):
            bp=N('ShaderNodeBump'); bp.inputs['Strength'].default_value=min(st,1); bp.inputs['Distance'].default_value=di; lk(src,bp.inputs['Height'])
            if prev: lk(prev.outputs[0],bp.inputs['Normal'])
            prev=bp
        lk(prev.outputs[0],b.inputs['Normal'])
        mr=N('ShaderNodeMapRange'); mr.inputs[1].default_value=.35; mr.inputs[2].default_value=.65; mr.inputs[3].default_value=rough-.13; mr.inputs[4].default_value=rough+.16; lk(nz(13,8),mr.inputs[0]); lk(mr.outputs[0],b.inputs['Roughness'])
        cr=N('ShaderNodeValToRGB'); cr.color_ramp.elements[0].position=.33; cr.color_ramp.elements[1].position=.68; cr.color_ramp.elements[0].color=(*[v*g('mlo',.8) for v in col],1); cr.color_ramp.elements[1].color=(*[v*g('mhi',1.25) for v in col],1); lk(nz(5,4),cr.inputs[0]); lk(cr.outputs[0],b.inputs['Base Color'])
    return m
me.materials.append(mat('skin',g('col',(.10,.055,.038)),g('rough',.42),g('sss',.15),g('spec',.5),g('bump',.25),g('coat',.15)))
for x,y,z,r in json.load(open(n+'.json')):
    x,y,z=yw(np.array([[x,y,z]]))[0]
    bpy.ops.mesh.primitive_uv_sphere_add(segments=48,ring_count=32,radius=r*10*g('eye',.99),location=(x*10,-z*10,y*10)); e=bpy.context.object; bpy.ops.object.shade_smooth(); e.data.materials.append(mat('eye',(.03,.016,.012),.7))

if g('hair',1):
    Z=np.load(g('hairf','hair.npz')); rng=np.random.default_rng(2); fn=np.zeros_like(V); f=np.cross(V[T[:,1]]-V[T[:,0]],V[T[:,2]]-V[T[:,0]]); [np.add.at(fn,T[:,i],f) for i in range(3)]; fn/=np.linalg.norm(fn,axis=1)[:,None]+1e-12
    def hairs(nm,root,tip,mid,rad,m):
        h=bpy.data.hair_curves.new(nm); h.add_curves([3]*len(root)); q=np.stack([root,mid,tip],1).reshape(-1,3).astype('f4'); h.attributes['position'].data.foreach_set('vector',q.ravel()) if 'position' in h.attributes else None
        ra=h.attributes.get('radius') or h.attributes.new('radius','FLOAT','POINT'); ra.data.foreach_set('value',np.tile([rad,rad*.8,rad*.15],len(root)).astype('f4')); ob=bpy.data.objects.new(nm,h); sc.collection.objects.link(ob); h.materials.append(m)
    hm=mat('hair',(.012,.008,.006),.38)
    def at(t,w): t=MAP[t]; return (V[t]*w[...,None]).sum(1),(fn[t]*w[...,None]).sum(1)
    up=np.array([0,0,1.])
    p,nn=at(Z['st'],Z['sw']); L=g('stub',.0075)*rng.uniform(.6,1.2,len(p))[:,None]; tip=p+(nn*.75+rng.normal(0,.35,p.shape)-up*.35)*L; g('stubble',0) and hairs('st',p-nn*.002,tip,(p+tip)/2,g('srad',.00055),hm)
    p,nn=at(Z['bt'],Z['bw']); ce=Z['lc'][:,:3]; side=np.sign((np.load(g('sxf','sx.npy')))[Z['bt']][:,0,0])[:,None]
    ax=V[MAP[Z['li'][:1]]]*0; hx=np.load('hx.npy'); lat=hx*side; uu=np.clip((np.abs(np.load(g('sxf','sx.npy'))[Z['bt']][:,0,0])-.0075)/.0265,0,1)[:,None]; d=lat*(.55+.45*uu)+up*(.75-1.05*uu)+rng.normal(0,.13,p.shape); d=d-nn*(d*nn).sum(1,keepdims=True)*.93; L=.040*rng.uniform(.6,1.15,len(p))[:,None]; tip=p+d*L; bm=mat('brow',(.016,.009,.007),.6); g('brow',0) and hairs('br',p-nn*.002,tip,p+d*L*.5+nn*.0015,.00085,bm)
    q=MAP[Z['li']]; p=V[q]; az_=Z['la'][:,None]; d=np.load('hf.npy')*np.cos(az_)+np.load('hx.npy')*np.sin(az_); d=d+rng.normal(0,.07,p.shape); L=g('ll',.040)*rng.uniform(.65,1.1,len(p))[:,None]; g('lash',1) and hairs('la',p,p+d*L*.92-up*L*.42,p+d*L*.5-up*L*.38,.0008,hm)
def area(loc,to,sz,pw,col=(1,1,1),sy=None,gloss=1):
    l=bpy.data.lights.new('l','AREA'); l.size=sz; l.energy=pw; l.color=col
    if sy: l.shape='RECTANGLE'; l.size_y=sy
    q=bpy.data.objects.new('l',l); q.location=loc; q.rotation_euler=(Vector(to)-Vector(loc)).to_track_quat('-Z','Y').to_euler(); sc.collection.objects.link(q); q.visible_glossy=bool(gloss); return q
H=(0,0,8.8)
# camera looks along +y; the body faces +x
for L in g('lights',[]): area(*L)
w=bpy.data.worlds.new('w'); w.use_nodes=True; sc.world=w; bg=next(x for x in w.node_tree.nodes if x.type=='BACKGROUND'); bg.inputs[0].default_value=(1,1,1,1); bg.inputs[1].default_value=g('amb',.03)
c=bpy.data.cameras.new('c'); c.type='PERSP'; c.lens=g('lens',110); co=bpy.data.objects.new('c',c); d=g('dist',16); cz=g('cz',8.35); cx=g('cx',.15); co.location=(cx,-d,cz); co.rotation_euler=(math.pi/2,0,0); sc.collection.objects.link(co); sc.camera=co; c.sensor_fit='VERTICAL'; c.sensor_height=36; c.lens=36*d/g('span',4.6)
sc.render.engine='CYCLES'; sc.cycles.samples=g('spp',64); sc.cycles.use_denoising=True; sc.render.film_transparent=True; sc.render.resolution_x=g('w',600); sc.render.resolution_y=g('h',800); sc.view_settings.view_transform='AgX' if g('agx',0) else 'Standard'; sc.render.image_settings.color_mode='RGBA'; sc.render.image_settings.color_depth='16'
sc.render.filepath=sys.argv[2]; bpy.ops.render.render(write_still=True)
