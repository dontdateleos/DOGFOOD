import json,sys
from plight import *
R=dict(squat=.4,squat0=.4,dead=.42,press=.34,row=.42)
def go(n,o,plates=True,**k):
    light(n,o,**k)
    if n in R and plates:
        h=json.load(open(f'pose-{n}.json'))['hands'];plate(n,o,(h[0][1]+h[1][1])/2,(h[0][2]+h[1][2])/2,np.pi*R[n],k.get('black',False),k.get('alpha',1))
if __name__=='__main__':
    n,o=sys.argv[1:3];go(n,o,**eval(sys.argv[3] if len(sys.argv)>3 else '{}'))
