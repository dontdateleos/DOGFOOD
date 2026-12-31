import numpy as np,sys,json
# arms down, then only what the page shows (above the hip), as raw floats for the drawer
k=sys.argv[1]; deg=float(sys.argv[2]) if len(sys.argv)>2 else 0
z=np.load(k+'.npz'); P=z['P'].astype('f8'); T=z['T']; e=z['e']
ss=lambda a,b,v:(lambda t:t*t*(3-2*t))(np.clip((v-a)/(b-a),0,1))
if deg:
    S=np.array([.098,.808,-.010])
    for g in(1,-1):
        x=P[:,0]*g; w=ss(.070,.135,x-(P[:,1]-.80)*.25)*ss(.55,.60,P[:,1]+x)*(x>0); a=np.radians(deg)*w
        dx=x-S[0]; dy=P[:,1]-S[1]; c,s=np.cos(a),np.sin(a); P[:,0]=np.where(x>0,(S[0]+dx*c+dy*s)*g,P[:,0]); P[:,1]=np.where(x>0,S[1]-dx*s+dy*c,P[:,1])
if k=='m':
  for g in(1,-1):   # a plain mannequin's chest
      c=np.array([.076*g,.713]); d=np.hypot(P[:,0]-c[0],P[:,1]-c[1]); f=P[:,2]>.035
      r=f&(d>.017)&(d<.030); q=f&(d<.024); B=lambda M:np.stack([np.ones(len(M)),M[:,0]-c[0],M[:,1]-c[1],(M[:,0]-c[0])**2,(M[:,1]-c[1])**2,(M[:,0]-c[0])*(M[:,1]-c[1])],1)
      k2=np.linalg.lstsq(B(P[r]),P[r][:,2],rcond=None)[0]; w=1-ss(.011,.024,d[q]); P[q,2]+=(B(P[q])@k2-P[q,2])*w
else:
  # a fitted top, not a chest: the front between collarbone and ribs drawn to one smooth sheet through what surrounds it
  x,y,zz=P.T; N=np.zeros_like(P); f=np.cross(P[T[:,1]]-P[T[:,0]],P[T[:,2]]-P[T[:,0]]); [np.add.at(N,T[:,i],f) for i in range(3)]
  fr=(N[:,2]>0)&(zz>.012)&(np.abs(x)<.118)&(y>.60)&(y<.86)
  B=lambda M:np.stack([M[:,0]**a*(M[:,1]-.72)**b for a in(0,2,4) for b in range(5) if a+b<6],1)
  hole=ss(.655,.685,y)*(1-ss(.772,.800,y))*(1-ss(.088,.108,np.abs(x)))
  r=fr&(hole<.05)&(y>.63)&(y<.825)&(np.abs(x)<.108); c=np.linalg.lstsq(B(P[r]),P[r][:,2],rcond=None)[0]; q=np.where(fr&(hole>0))[0]
  P[q,2]+=(B(P[q])@c+.004*np.exp(-((y[q]-.725)/.035)**2)-P[q,2])*hole[q]*.93
keep=(P[T][:,:,1].max(1)>.38)&~((P[T][:,:,0].min(1)>.112)&(P[T][:,:,1].max(1)<.725)); T=T[keep]; u,i=np.unique(T,return_inverse=True); P[u].astype('<f4').tofile(k+'.pos'); i.reshape(-1).astype('<u4').tofile(k+'.idx'); json.dump(e.tolist(),open(k+'.json','w')); print(k,len(u),len(T))
