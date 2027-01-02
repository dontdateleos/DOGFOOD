"""film.py part <who> <ink> <in|on> <k> <n> | enc <who> <ink> <in|on>: one film's frames, then the film.
A frame is the figure's colours over its cover (how solid it is), one above the other; the app puts the two together."""
import sys,os,subprocess,numpy as np,cv2
from functools import lru_cache
S=os.environ["FILM"].rstrip("/")+"/"   # the folder with lit/ (../studio/lit.py)
X0,Y0,W,H=-34,4,480,496; sc=2; FPS=24
T=4.875; BR=6.0; DR=BR   # the arrival; then one breath, round and round (no turn: owner, 1 January 2027)
BOX={'male':(129,84,294,516.6),'female':(129,84,294,516.6)}
STOPS=[(0xffffff,0),(0xfbfaff,18),(0xf3eefd,30),(0xe4daf9,40),(0xcdbbf3,48),(0xac90e6,55),(0x8460d2,61.5),(0x5c35ae,67),(0x391b7a,72.5),(0x210e4a,78),(0x130829,84),(0x0c0519,92),(0x0a0414,100)]
sm=lambda a,b,t:(lambda u:u*u*(3-2*u))(min(1,max(0,(t-a)/(b-a))))
def ground(xx,yy):   # Studio White's page there, and the light behind the head (TrainFront's HeadLight)
    at=(yy+47)/844*100; g=np.stack([np.interp(at,[p for _,p in STOPS],[(k>>s)&255 for k,_ in STOPS]) for s in(16,8,0)],-1)/255
    w=.75*np.exp(-((xx-300)/150)**2-((yy-188)/165)**2)*np.clip((403-yy)/175,0,1)**1.5; return (g+(1-g)*w[...,None]).astype('f4')
def onpage(c,xx,yy): l=c.max(-1,keepdims=True)/255; return c*(1-l)+c*l*ground(xx,yy)   # the brightest light is the page's own colour
def frame(who,ink,t,entering):
    @lru_cache(6)
    def fig(tag): return np.load(S+f'lit/{who}-{ink}-{tag}.npy').astype('f4')
    def mix(pre,p,n,loop=False):
        i=int(np.floor(p)); f=p-i; g=lambda j:fig(f'{pre}{(j%n if loop else min(j,n-1)):02d}'); a=g(i); return a if f<1e-4 else a*(1-f)+g(i+1)*f
    if entering: e=sm(0,T,t)*.75+(1-(1-min(1,t/T))**2.4)*.25; m=mix('p',e*47,48)
    else: e=1; m=fig('p47')
    z=1+.13*(1-e); cx=-16*(1-e); b=(.5-.5*np.cos(2*np.pi*t/(T if entering else BR)))**1.25
    yy,xx=np.mgrid[0:H*sc,0:W*sc].astype('f4'); xx=(xx+.5)/sc+X0; yy=(yy+.5)/sc+Y0
    px,py=(xx-292+cx)/z+292,(yy-168)/z+168
    sh=np.exp(-((py-330)/62)**2); ch=np.exp(-((py-400)/85)**2)
    sy=py+b*(4.0*sh+.9*np.exp(-((py-165)/90)**2)); sx=276+(px-276)/(1+b*(.034*ch+.012*sh))
    bx,by,bw,bh=BOX[who]; ih,iw=m.shape[:2]; m=cv2.GaussianBlur(m,(0,0),.45)
    m=cv2.remap(m,((sx-bx)/bw*iw-.5).astype('f4'),((sy-by)/bh*ih-.5).astype('f4'),cv2.INTER_LINEAR,borderMode=cv2.BORDER_CONSTANT,borderValue=0)
    c,al=m[...,:3],m[...,3:]
    if ink=='white':
        c=onpage(c,xx,yy)
    if entering:
        f=1+.25*(1-e) if ink=='white' else 1+.12*(1-e); c=np.minimum(c*f,al); v=sm(0,.9,t); c,al=c*v,al*v
    return np.vstack([c,np.repeat(al,3,2)]).clip(0,255)
def count(kind): return int(round((T if kind=='in' else DR)*FPS))
if __name__=='__main__':
    a=sys.argv
    if a[1]=='cover':   # the still picture the films end on, for the app
        from PIL import Image
        who,ink=a[2:4]; m=np.load(S+f'lit/{who}-{ink}-still.npy').astype('f4'); al=m[...,3:]; c=np.where(al>0,m[...,:3]/np.maximum(al,1)*255,0); bx,by,bw,bh=BOX[who]
        if ink=='white':
            yy,xx=np.mgrid[0:m.shape[0],0:m.shape[1]].astype('f4'); k=onpage(m[...,:3],bx+(xx+.5)/m.shape[1]*bw,by+(yy+.5)/m.shape[0]*bh); c=np.where(al>0,k/np.maximum(al,1)*255,0)
        Image.fromarray(np.dstack([c,al]).clip(0,255).round().astype('u1')).save(a[4],optimize=True)
    if a[1]=='still':
        from PIL import Image
        f=frame(a[2],a[3],float(a[5]),a[4]=='in'); n=H*sc; c,al=f[:n],f[n:]/255
        yy=(np.arange(n)+.5)/sc+Y0; g=np.stack([np.interp((yy+47)/844*100,[p for _,p in STOPS],[(k>>s)&255 for k,_ in STOPS]) for s in(16,8,0)],-1)[:,None] if a[3]=='white' else np.full((n,1,3),14.)
        Image.fromarray((c+g*(1-al)).clip(0,255).astype('u1')).save(a[6])
    if a[1]=='part':
        _,_,who,ink,kind,k,n=a; d=S+f'v/{who}-{ink}-{kind}'; os.makedirs(d,exist_ok=True); rng=np.random.default_rng(int(k))
        for i in range(int(k),count(kind),int(n)):
            f=frame(who,ink,i/FPS,kind=='in'); f[:H*sc]+=rng.random(f[:H*sc].shape[:2])[...,None]-.5
            cv2.imwrite(f'{d}/{i:04d}.png',np.rint(f).clip(0,255).astype('u1')[...,::-1],[cv2.IMWRITE_PNG_COMPRESSION,1])
    if a[1]=='enc':
        _,_,who,ink,kind=a; d=S+f'v/{who}-{ink}-{kind}'
        subprocess.run(['ffmpeg','-y','-loglevel','error','-framerate',str(FPS),'-i',d+'/%04d.png','-vf','scale=out_color_matrix=bt709:out_range=tv,format=yuv420p','-c:v','libx264','-profile:v','high','-crf','19','-preset','slow','-threads','2','-g','24','-bf','2','-colorspace','bt709','-color_primaries','bt709','-color_trc','bt709','-color_range','tv','-movflags','+faststart','-an',S+f'out/figure-{who}-{ink}-{kind}.mp4'],check=True)
