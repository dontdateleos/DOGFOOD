import gzip,json,struct,numpy as np
import os
A=os.environ['ARA3D']+'/'
def load(f):
    d=gzip.open(A+f).read(); n=struct.unpack('<I',d[4:8])[0]; h=json.loads(d[8:8+n]); 
    b=8+n; b+=(-b)%4 if False else 0
    T=dict(Uint32Array='<u4',Float32Array='<f4',Uint8Array='u1',Uint16Array='<u2',Int16Array='<i2',Int32Array='<i4',Int8Array='i1')
    return h,{a['name']:np.frombuffer(d,T[a['type']],a['length'],b+a['offset']) for a in h['arrays']}
