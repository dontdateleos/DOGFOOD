import bpy,sys,numpy as np
bpy.ops.wm.open_mainfile(filepath=sys.argv[1],load_ui=False)
for k,s in(('m','male'),('f','female')):
    o=bpy.data.objects[f'GEO-body_{s}_realistic']
    if o.name not in bpy.context.view_layer.objects: bpy.context.scene.collection.objects.link(o)
    o.hide_viewport=False; md=o.modifiers[0]; md.levels=3; md.show_viewport=True
    for m in o.modifiers: print(s,m.type,m.show_viewport,m.levels)
    dg=bpy.context.evaluated_depsgraph_get(); dg.update(); me=o.evaluated_get(dg).to_mesh(); me.calc_loop_triangles()
    P=np.empty(len(me.vertices)*3,'f4'); me.vertices.foreach_get('co',P); P=P.reshape(-1,3); T=np.empty(len(me.loop_triangles)*3,'i4'); me.loop_triangles.foreach_get('vertices',T); T=T.reshape(-1,3)
    P=np.stack([P[:,0],P[:,2],-P[:,1]],1); lo=P[:,1].min(); H=np.ptp(P[:,1]); P[:,1]-=lo; P/=H; P[:,0]-=(P[:,0].max()+P[:,0].min())/2
    e=[]
    for q in 'LR':
        b=bpy.data.objects[f'GEO-body_{s}_realistic.eye.{q}']; v=np.array([(b.matrix_world@x.co)[:] for x in b.data.vertices]); w=np.array(o.matrix_world.translation); c=(v.max(0)+v.min(0))/2-w; e.append([c[0]/H,(c[2]-lo)/H,-c[1]/H,float(np.ptp(v[:,0])/2/H)])
    np.savez(f'{k}.npz',P=P,T=T,e=np.array(e)); print(k,P.shape,T.shape,H,P.min(0),P.max(0),e)
