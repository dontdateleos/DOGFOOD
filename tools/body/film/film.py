"""film.py part <who> <ink> <in|on> <k> <n> | enc <who> <ink> <in|on>: one film's frames, then the film.
A frame is the figure's colours over its cover (how solid it is), one above the other; the app puts the two together."""
import sys,os,subprocess,numpy as np,cv2
from functools import lru_cache
S=os.environ["FILM"].rstrip("/")+"/"   # the folder with orb/ (the man, by ../spin) and wom/w/ (the woman, by woman.sh)
X0,Y0,W,H=-34,4,480,496; sc=2; FPS=24
BR=4.875; T=BR; DR=3*BR
BOX={'male':(-40,57,611.5,611.5),'female':(-14,55,554.4,639.1)}
WHERE={'male':(.43,.72),'female':(.40,.66)}
SIDE={'male':((34,42,137,.7),(-30,75,281,2.5),(64,55,383,1.0)),'female':((34,42,137,.7),(-30,75,281,2.5),(64,55,383,1.0))}
CUT=[l.split()[0] for l in open(S+'orb/list')]
STOPS=[(0xffffff,0),(0xfbfaff,18),(0xf3eefd,30),(0xe4daf9,40),(0xcdbbf3,48),(0xac90e6,55),(0x8460d2,61.5),(0x5c35ae,67),(0x391b7a,72.5),(0x210e4a,78),(0x130829,84),(0x0c0519,92),(0x0a0414,100)]
def load(who): 
    src=open(S+'orb/train-tone.py').read().replace("R=sys.argv[1].rstrip('/')+'/'","R=''").split("if __name__")[0]; G={}; exec(src,G); return G
def base(who): return S+('orb/b-t.png' if who=='male' else 'wom/w/p47-white.png')
def chin(who):
    from PIL import Image
    a=np.asarray(Image.open(base(who)))[...,3]>128; w=a.shape[1]; top=np.where(a.any(1))[0].min(); right=np.array([w-1-r[::-1].argmax() if r.any() else 0 for r in a]); s=right[top+150:top+420]; return top,top+150+int(np.argmin(np.convolve(np.diff(s.astype(float)),np.ones(9),'same')))
def prep(who,tag):
    from PIL import Image
    G=load(who); top,ch=chin(who); src=S+(f'orb/{tag}-t.png' if who=='male' else f'wom/w/{tag}-white.png'); a=np.asarray(Image.open(src)).astype('f4')
    d=S+f'wom/g/{who}-{tag}/'; os.makedirs(d,exist_ok=True); G['R']=d; hh=a.shape[0]; h=(np.arange(hh)+.5)/hh
    for ink in('white','black'):
        b=a.copy()
        if ink=='black':
            dk,l,dk2,l2=[np.array(c,'f4') for c in((15,11,13),(229,226,231),(46,44,48),(236,235,238))]; t=(a[...,:3]-dk)/(l-dk); b[...,:3]=dk2+t*(l2-dk2)
        Image.fromarray(b.clip(0,255).astype('u1')).save(d+f'front-{who}-{ink}.png')
        q=np.asarray(G['grade'](who,ink,ch,ch-top)).astype('f4')
        if ink=='white':
            L=q[...,:3]@np.array([.3,.59,.11],'f4'); c=np.stack([np.interp(L,[0,30,100,170,255],v) for v in([8,27,92,164,236],[5,20,74,143,226],[14,37,122,199,250])],-1)
        else: c=q[...,:3]
        s0,s1=WHERE[who]; u=np.clip((h-s0)/(s1-s0),0,1); al=q[...,3]/255*(1-u*u*(3-2*u))[:,None]   # eases in and out: a straight fade showed as a line across the chest
        o=np.dstack([c*al[...,None],al*255]).clip(0,255); np.save(S+f'wom/g/{who}-{ink}-{tag}.npy',np.rint(o).astype('u1'))   # colours already times cover
    import shutil; shutil.rmtree(d)
sm=lambda a,b,t:(lambda u:u*u*(3-2*u))(min(1,max(0,(t-a)/(b-a))))
def frame(who,ink,t,entering):
    @lru_cache(6)
    def fig(tag): return np.load(S+f'wom/g/{who}-{ink}-{tag}.npy').astype('f4')
    def mix(pre,p,n,loop=False):
        i=int(np.floor(p)); f=p-i; g=lambda j:fig(f'{pre}{(j%n if loop else min(j,n-1)):02d}'); a=g(i); return a if f<1e-4 else a*(1-f)+g(i+1)*f
    if entering: e=sm(0,T,t)*.75+(1-(1-min(1,t/T))**2.4)*.25; m=mix('p',e*47,48)
    else: e=1; m=mix('q',(t/DR%1)*36,36,True)
    z=1+.13*(1-e); cx=-16*(1-e); b=(.5-.5*np.cos(2*np.pi*t/BR))**1.25
    yy,xx=np.mgrid[0:H*sc,0:W*sc].astype('f4'); xx=(xx+.5)/sc+X0; yy=(yy+.5)/sc+Y0
    px,py=(xx-292+cx)/z+292,(yy-168)/z+168
    sh=np.exp(-((py-298)/62)**2); ch=np.exp(-((py-383)/85)**2)
    sy=py+b*(2.6*sh+.7*np.exp(-((py-153)/90)**2)); sx=276+(px-276)/(1+b*(.022*ch+.008*sh))
    bx,by,bw,bh=BOX[who]; ih,iw=m.shape[:2]; m=cv2.GaussianBlur(m,(0,0),.45)
    m=cv2.remap(m,((sx-bx)/bw*iw-.5).astype('f4'),((sy-by)/bh*ih-.5).astype('f4'),cv2.INTER_LINEAR,borderMode=cv2.BORDER_CONSTANT,borderValue=0)
    c,al=m[...,:3],m[...,3:]
    if ink=='white':
        # times the page behind it, so it sits on the violet as the still picture does
        at=(yy[:,0]+47)/844*100; g=np.stack([np.interp(at,[p for _,p in STOPS],[(k>>s)&255 for k,_ in STOPS]) for s in(16,8,0)],-1)/255; c=c*g[:,None]
    else: c=(c@np.array([.3,.59,.11],'f4'))[...,None]*np.array([.97,.97,1.015],'f4')   # Studio Black's figure is plain grey
    if entering:
        f=1+.25*(1-e) if ink=='white' else 1+.12*(1-e); c=np.minimum(c*f,al); v=sm(0,.9,t); c,al=c*v,al*v
    return np.vstack([c,np.repeat(al,3,2)]).clip(0,255)
def count(kind): return int(round((T if kind=='in' else DR)*FPS))
if __name__=='__main__':
    a=sys.argv
    if a[1]=='prep': prep(a[2],a[3])
    if a[1]=='still':
        from PIL import Image
        f=frame(a[2],a[3],float(a[5]),a[4]=='in'); n=H*sc; c,al=f[:n],f[n:]/255
        yy=(np.arange(n)+.5)/sc+Y0; g=np.stack([np.interp((yy+47)/844*100,[p for _,p in STOPS],[(k>>s)&255 for k,_ in STOPS]) for s in(16,8,0)],-1)[:,None] if a[3]=='white' else np.full((n,1,3),14.)
        Image.fromarray((c+g*(1-al)).clip(0,255).astype('u1')).save(a[6])
    if a[1]=='part':
        _,_,who,ink,kind,k,n=a; d=S+f'wom/v/{who}-{ink}-{kind}'; os.makedirs(d,exist_ok=True); rng=np.random.default_rng(int(k))
        for i in range(int(k),count(kind),int(n)):
            f=frame(who,ink,i/FPS,kind=='in'); f[:H*sc]+=rng.random(f[:H*sc].shape[:2])[...,None]-.5
            cv2.imwrite(f'{d}/{i:04d}.png',np.rint(f).clip(0,255).astype('u1')[...,::-1],[cv2.IMWRITE_PNG_COMPRESSION,1])
    if a[1]=='enc':
        _,_,who,ink,kind=a; d=S+f'wom/v/{who}-{ink}-{kind}'
        subprocess.run(['ffmpeg','-y','-loglevel','error','-framerate',str(FPS),'-i',d+'/%04d.png','-vf','scale=out_color_matrix=bt709:out_range=tv,format=yuv420p','-c:v','libx264','-profile:v','high','-crf','19','-preset','slow','-threads','2','-g','24','-bf','2','-colorspace','bt709','-color_primaries','bt709','-color_trc','bt709','-color_range','tv','-movflags','+faststart','-an',S+f'wom/out/figure-{who}-{ink}-{kind}.mp4'],check=True)
