import json,sys
L1=[[[-3.5,4.5,10],[0,0,8.6],3,480,[1,0.95,0.9]],[[4,4,9.5],[0,0,8.8],3,360,[1,0.95,0.9]],[[0,3,13],[0,0,9],3,250]]
LK=[[[-3.5,4.5,10],[0,0,8.6],3,430,[0.74,0.55,1]],[[4,4,9.5],[0,0,8.8],3,330,[0.74,0.55,1]],[[0,3,13],[0,0,9],3,200,[0.76,0.6,1]]]
def spec(who,ink,**k):
    d=dict(mesh='q',yaw=1.02,brow=1,span=5.8,cz=7.6,cx=0.1,sss=0,w=1050,h=1845,spp=28,bump=0,coat=.15,rough=.42,spec=.5,amb=.03)
    if who=='female': d.update(mesh='qb',hairf='hb.npz',sxf='sxf.npy',spp=24)
    d.update(lights=L1 if ink=='white' else LK,col=[0.10,0.055,0.038] if ink=='white' else [0.10,0.06,0.05]); d.update(k); return d
if __name__=='__main__': print(json.dumps(spec(sys.argv[1],sys.argv[2],**json.loads(sys.argv[3] if len(sys.argv)>3 else '{}'))))
