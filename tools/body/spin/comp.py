import numpy as np,runpy,os,sys
from PIL import Image,ImageDraw
from functools import lru_cache
import subprocess
g=runpy.run_path('train-tone.py',run_name='x') if 0 else None
src=open('train-tone.py').read().replace("R=sys.argv[1].rstrip('/')+'/'","R=''").split("if __name__")[0]; G={}; exec(src,G)
pg=np.asarray(Image.open('../bare.png').convert('RGB')).astype('f4')/255; pn=np.asarray(Image.open('../bare2.png').convert('RGB')).astype('f4')/255; H,W=pg.shape[:2]; sc=W/390
def chin0():
    a=np.asarray(Image.open('b-t.png'))[...,3]>128; top=np.where(a.any(1))[0].min(); right=np.array([1499-r[::-1].argmax() if r.any() else 0 for r in a]); s=right[top+150:top+420]; return top,top+150+int(np.argmin(np.convolve(np.diff(s.astype(float)),np.ones(9),'same')))
TOP,CHIN=chin0()
def prep(i):
    import shutil
    os.makedirs(f'w{i}',exist_ok=True); shutil.copy(f'f{i:02d}-t.png',f'w{i}/front-male-white.png'); G['R']=f'w{i}/'
    a=np.asarray(G['grade']('male','white',CHIN,CHIN-TOP)).astype('f4'); L=a[...,:3]@np.array([.3,.59,.11])
    q=np.stack([np.interp(L,[0,30,100,170,255],c) for c in ([8,27,92,164,236],[5,20,74,143,226],[14,37,122,199,250])],-1)
    h=(np.arange(1500)+.5)/1500; u=np.clip((h-.43)/.29,0,1); al=a[...,3]/255*((1-u*u*(3-2*u)))[:,None]
    f=1-al[...,None]*(1-q/255); f=f[:1200]                    # what the page is multiplied by
    n=int(611.5*sc); im=Image.fromarray((f*255).clip(0,255).astype('u1')).resize((n,int(n*1200/1500)),Image.LANCZOS); im.putalpha(Image.fromarray((np.clip(al[:1200]*1.6,0,1)*255).astype('u1')).resize(im.size)); im.save(f'x{i:02d}.png')
if sys.argv[1]=='prep': prep(int(sys.argv[2])); sys.exit()
@lru_cache(60)
def mul(i): return np.asarray(Image.open(f'x{i:02d}.png')).astype('f4')/255
X,Y=round(-40*sc),round(104*sc)
def frame(rot,dots):
    p=(rot-1.0)/.025; i=int(np.clip(np.floor(p),0,44)); t=p-i; m=mul(i)*(1-t)+mul(i+1)*t
    o=pg.copy(); h,w=m.shape[:2]; x0=max(0,-X); ww=min(w-x0,W-max(0,X)); hh=min(h,H-Y); o[Y:Y+hh,max(0,X):max(0,X)+ww]*=0; q=m[:hh,x0:x0+ww]; s_=np.s_[Y:Y+hh,max(0,X):max(0,X)+ww]; o[s_]=(pg[s_]*(1-q[...,3:])+pn[s_]*q[...,3:])*q[...,:3]
    im=Image.fromarray((o*255).clip(0,255).astype('u1')); d=rot-1.33
    if dots>0:
        k=3; lay=Image.new('L',(W*k,H*k)) ; D=ImageDraw.Draw(lay)
        for s,z,y in((34,42,184),(-30,75,328),(64,55,430)):
            x=265.8+s*np.cos(d)+z*np.sin(d); r=4.5; D.ellipse([(x-r)*sc*k,(y-r)*sc*k,(x+r)*sc*k,(y+r)*sc*k],fill=int(255*dots))
        im.paste((255,214,10),(0,0),lay.resize((W,H),Image.LANCZOS))
    return im
def go(out,secs,rotf,dotf):
    w,h=W//2*2,H//2*2
    p=subprocess.Popen(['ffmpeg','-y','-loglevel','error','-f','rawvideo','-pix_fmt','rgb24','-s',f'{w}x{h}','-r','30','-i','-','-vf','scale=780:-2','-c:v','libx264','-crf','18','-preset','fast','-pix_fmt','yuv420p','-movflags','+faststart',out],stdin=subprocess.PIPE)
    for n in range(int(secs*30)): p.stdin.write(frame(rotf(n/30),dotf(n/30)).crop((0,0,w,h)).tobytes())
    p.stdin.close(); p.wait()
e=lambda t:1-(1-min(1,max(0,t)))**3.2
dr=lambda t:.15*np.sin(2*np.pi*max(0,t)/12)
if sys.argv[1]=='arrive': go('arrive.mp4',16,lambda t:1.33+.64*(1-e(t/3.4))+(-dr(t-3.0) if t>3 else 0),lambda t:np.clip((t-2.6)/.6,0,1))
if sys.argv[1]=='still': frame(float(sys.argv[2]),1).save('still.png')
