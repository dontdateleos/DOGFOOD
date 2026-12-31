"""A small bow of the head: shut.py m|f [bow degrees]"""
import numpy as np,json,sys
who=sys.argv[1]; bow=np.radians(float(sys.argv[2]) if len(sys.argv)>2 else 7); src=sys.argv[3]
if who=='m':
    P=np.fromfile(src+'m.pos','<f4').reshape(-1,3).astype(float); T=np.fromfile(src+'m.idx','<u4').reshape(-1,3); E=np.array(json.load(open(src+'m.json')))
else:
    M=json.load(open(src+'mesh.json')); P=np.array(M['f']['p']).reshape(-1,3); q=np.array(M['f']['f']).reshape(-1,4); T=np.vstack([q[:,:3],q[:,[0,2,3]]]); E=np.array([list(e[:3])+[.0078] for e in M['f']['eye']])
BAND,SMOOTH,REACH=(16,60,26) if who=='m' else (13,20,26)
ss=lambda a,b,v:(lambda t:t*t*(3-2*t))(np.clip((v-a)/(b-a),0,1))
print(who,len(P),E)
# the bow: the head turns down about the top of the neck
ax=np.array([.86,.0]); w=ss(.825,.90,P[:,1]); an=bow*w; y,z=P[:,1]-ax[0],P[:,2]-ax[1]; P[:,1]=ax[0]+y*np.cos(an)-z*np.sin(an); P[:,2]=ax[1]+z*np.cos(an)+y*np.sin(an)
for e in E: y,z=e[1]-ax[0],e[2]-ax[1]; e[1]=ax[0]+y*np.cos(bow)-z*np.sin(bow); e[2]=ax[1]+z*np.cos(bow)+y*np.sin(bow)
if who=='m':
    P.astype('<f4').tofile('m.pos'); T.astype('<u4').tofile('m.idx'); json.dump(E.tolist(),open('m.json','w'))
else: M['f']['p']=P.reshape(-1).tolist(); M['f']['eye']=E[:,:3].tolist(); json.dump({'f':M['f']},open('mesh.json','w'))
print(E)
