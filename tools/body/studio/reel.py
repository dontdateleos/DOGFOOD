"""reel.py <male|female> <out folder> <width> <frame>…: the coming-down film's angles, 0 (high, turned to us) to 47 (the profile), both lights.
The scene is r.py's, built once; the body turns under lights that stay with the camera."""
import sys,json,math,os
from spec import spec,L1,LK
who,out,w=sys.argv[1],sys.argv[2],int(sys.argv[3]); fr=[int(i) for i in sys.argv[4:]]
s=spec(who,'white',w=w,h=round(w*1845/1050)); src=open('r.py').read(); src=src[:src.rindex('sc.render.filepath')]
sys.argv=['r.py',json.dumps(s),'']; exec(src)
import mathutils
sc.render.use_persistent_data=True; sc.render.threads_mode='FIXED'; sc.render.threads=int(os.environ.get('TH','2'))
M=mathutils.Matrix; up=M.Translation((0,0,8)); body=[o for o in bpy.data.objects if o.type not in('LIGHT','CAMERA')]; base={o.name:o.matrix_world.copy() for o in body}
lamps=[o for o in bpy.data.objects if o.type=='LIGHT']; key=lambda o:tuple(round(v,1) for v in o.location)
skin=next(x for x in bpy.data.materials['skin'].node_tree.nodes if x.type=='BSDF_PRINCIPLED')
for i in fr:
    u=i/47; T_=up@M.Rotation(.65*(1-u),4,'X')@up.inverted()@M.Rotation(-.48*(1-u),4,'Z')
    for o in body: o.matrix_world=T_@base[o.name]
    for ink,L in(('white',L1),('black',LK)):
        for o in lamps:
            q=next(l for l in L if tuple(round(v,1) for v in l[0])==key(o)); o.data.energy=q[3]; o.data.color=q[4] if len(q)>4 else (1,1,1)
        skin.inputs['Base Color'].default_value=((.10,.055,.038,1) if ink=='white' else (.10,.06,.05,1))
        sc.render.filepath=f'{out}/{who}-{ink}-p{i:02d}.png'; bpy.ops.render.render(write_still=True)
