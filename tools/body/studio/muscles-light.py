# the front figure's skin under each of its lamps alone, on a ball: how bright each facing is
import re,sys,json
src=open('r.py').read(); i=src.index("n=g('mesh'"); j=src.index("def mat("); k=src.index("me.materials.append"); l=src.index("def area(")
from importlib import util
which=int(sys.argv[3]); body=src[:i]+src[j:k]+"""
bpy.ops.mesh.primitive_uv_sphere_add(segments=256,ring_count=128,radius=1.0,location=(0,0,%s)); e=bpy.context.object; bpy.ops.object.shade_smooth(); e.data.materials.append(mat('skin',g('col',0),g('rough',.42),0,g('spec',.5),0,g('coat',.15)))
"""%sys.argv[4]+src[l:]
body=body.replace("cz=g('cz',8.35)","cz=%s"%sys.argv[4]).replace("sc.render.image_settings.color_mode='RGBA'; sc.render.image_settings.color_depth='16'","sc.render.image_settings.file_format='OPEN_EXR'; sc.render.image_settings.color_mode='RGBA'; sc.render.image_settings.color_depth='32'")
from spec import spec,L1
s=spec('male','white',span=2.0,w=512,h=512,cx=0,spp=96); s['lights']=[L1[which][:4]] if which<3 else []; s['amb']=0 if which<3 else .03
sys.argv=['r',json.dumps(s),sys.argv[2]]
exec(compile(body,'r','exec'))
