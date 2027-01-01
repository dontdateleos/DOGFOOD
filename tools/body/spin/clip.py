# clip.py prep <tag> | clip.py still <t> <out> | clip.py part <k> <n> : the entrance from above, then the drift and the breath
import sys,numpy as np,cv2,os
from functools import lru_cache
A=sys.argv[:]; sys.argv=['comp.py','none']; src=open('comp.py').read().split("def prep(i)")[0]; exec(src)
import shutil
def prep(tag):
    os.makedirs('w'+tag,exist_ok=True); shutil.copy(tag+'-t.png',f'w{tag}/front-male-white.png'); G['R']=f'w{tag}/'
    a=np.asarray(G['grade']('male','white',CHIN,CHIN-TOP)).astype('f4'); L=a[...,:3]@np.array([.3,.59,.11])
    q=np.stack([np.interp(L,[0,30,100,170,255],c) for c in ([8,27,92,164,236],[5,20,74,143,226],[14,37,122,199,250])],-1)
    h=(np.arange(1500)+.5)/1500; u=np.clip((h-.43)/.29,0,1); al=a[...,3]/255*((1-u*u*(3-2*u)))[:,None]
    np.save('y'+tag+'.npy',(np.dstack([1-al[...,None]*(1-q/255),np.clip(al*1.6,0,1)])[:1200]*255).clip(0,255).astype('u1'))
if A[1]=='prep': prep(A[2]); sys.exit()
g0=np.asarray(Image.open('../bare0.png').convert('RGB').resize((W,H))).astype('f4')/255
@lru_cache(8)
def fig(t): return np.load(f'y{t}.npy').astype('f4')/255
def mix(pre,p,n,loop=False):
    i=int(np.floor(p)); f=p-i; a=fig(f'{pre}{i%n if loop else min(i,n-1):02d}')
    return a if f<1e-4 else a*(1-f)+fig(f'{pre}{(i+1)%n if loop else min(i+1,n-1):02d}')*f
sm=lambda a,b,t:(lambda u:u*u*(3-2*u))(min(1,max(0,(t-a)/(b-a))))
T,DR,BR=5.0,13.,4.9
K=611.5*sc/1500; yy,xx=np.mgrid[0:H,0:W].astype('f4')
def frame(t):
    e=sm(0,T,t)*.75+(1-(1-min(1,t/T))**2.4)*.25
    if t<T: m=mix('p',e*47,48); d=.48*e-.48
    else: a=((t-T)/DR)%1; m=mix('q',a*36,36,True); d=.13*np.sin(2*np.pi*a)
    # the camera: close on the head, drawing back to the page's own framing
    z=1+.55*(1-e); cx=(195-292)*(1-e)*.95; cy=(285-215)*(1-e)
    b=.5-.5*np.cos(2*np.pi*t/BR); b=b**1.25        # in a touch slower than out
    px,py=(xx/sc-292-cx)/z+292,(yy/sc-215-cy)/z+215
    # the breath: shoulders lift, the chest widens, the head barely moves
    sh=np.exp(-((py-345)/62)**2); ch=np.exp(-((py-430)/85)**2)
    sy=py+b*(2.6*sh+.7*np.exp(-((py-200)/90)**2)); sx=276+(px-276)/(1+b*(.022*ch+.008*sh))
    m=cv2.remap(m,((sx+40)*sc/K).astype('f4'),((sy-104)*sc/K).astype('f4'),cv2.INTER_AREA if 0 else cv2.INTER_LINEAR,borderMode=cv2.BORDER_CONSTANT,borderValue=(1,1,1,0))
    m=np.dstack([m[...,:3]**(1-.22*(1-e)),m[...,3:]]) if t<T else m
    w=sm(T-1.5,T-.3,t); A_=m[...,3:]; o=(g0*(1-w)+pg*w)*(1-A_)+(g0*(1-w)+pn*w)*A_; o=o*m[...,:3]*sm(-.2,.5,t)+g0*(1-sm(-.2,.5,t))
    im=Image.fromarray((o*255).clip(0,255).astype('u1')); dt=sm(T-.5,T+.2,t)
    if dt>0:
        k=3; lay=Image.new('L',(W*k,H*k)); D=ImageDraw.Draw(lay)
        for s,zz,y,up in((34,42,184,.7),(-30,75,328,2.5),(64,55,430,1.0)):
            x=265.8+s*np.cos(d)+zz*np.sin(d); x=276+(x-276)*(1+b*(.022 if y>400 else .008 if y>300 else 0)); y-=b*up; r=4.5*(.6+.4*dt)
            D.ellipse([(x-r)*sc*k,(y-r)*sc*k,(x+r)*sc*k,(y+r)*sc*k],fill=int(255*dt))
        im.paste((255,214,10),(0,0),lay.resize((W,H),Image.LANCZOS))
    return im
if A[1]=='still': frame(float(A[2])).save(A[3])
if A[1]=='part':
    k,n=int(A[2]),int(A[3]); N=int((T+DR)*30)
    for i in range(k,N,n): frame(i/30).crop((0,0,W//2*2,H//2*2)).save(f'v/{i:04d}.jpg',quality=96)
