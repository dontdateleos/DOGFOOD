# Drawings of Train's first screen. First run train-tone.py in the same folder for its figures (w-*.png); writes b.html there.
import numpy as np, base64
from PIL import Image
from scipy import ndimage as nd
from skimage import measure
import os; R=os.path.join(os.path.dirname(os.path.abspath(__file__)),'../../native/App/Resources/')
W,H=390,844
def b64(p): return base64.b64encode(open(p,'rb').read()).decode()
IM={(w,m):f'data:image/png;base64,'+b64(f'w-{w}-{m}.png') for w in('male','female') for m in('white','black')}
A={w:np.array(Image.open(f'w-{w}-white.png').convert('RGBA').resize((546,546) if w=='male' else (504,581)))[...,3]/255. for w in('male','female')}
def path(f,levels,sx=1,sy=1,ox=0,oy=0):
    out=[]
    for l in levels:
        d=''
        for c in measure.find_contours(f,l):
            if len(c)<12: continue
            c=c[::2]; d+='M'+'L'.join(f'{x*sx+ox:.1f} {y*sy+oy:.1f}' for y,x in c)
        out.append(d)
    return out
def hills(seed=0,amp=1.2):
    # the app's own landscape (Contours.swift)
    def rnd(a,b,k):
        v=np.sin(seed*12.9898+k*78.233)*43758.5453; v-=np.floor(v); return a+v*(b-a)
    w,h=300,700
    P=[[w,0,170,260,2.3*amp],[w*rnd(.15,.45,1),h*rnd(.5,.65,2),130,80,.55],[w*rnd(.6,.9,3),h*rnd(.7,.85,4),110,90,.45],[rnd(0,w*.5,5),rnd(60,h*.3,6),90,120,.35]]
    y,x=np.mgrid[0:651:3,0:301:3].astype(float); v=0*x
    for p in P: v=v+p[4]*np.exp(-(((x-p[0])/p[2])**2+((y-p[1])/p[3])**2))
    return path(v,[.08+(2.3-.08)*i/12 for i in range(1,12)],3*1.3,3*1.3)
def body(who,x,y,k,step=1,n=9,first=16,grow=1.22):
    # rings that follow the figure: the same distance out all the way round, softening as they go
    a=np.zeros((H+400,W+400)); im=Image.fromarray((A[who]*255).astype('uint8')); w,h=im.size; im=im.resize((int(w*k),int(h*k)))
    s=np.array(im)/255.; X,Y=int(x)+200,int(y)+200
    y0,x0=max(0,Y),max(0,X); sub=s[y0-Y:,x0-X:]; hh=min(sub.shape[0],a.shape[0]-y0); ww=min(sub.shape[1],a.shape[1]-x0); a[y0:y0+hh,x0:x0+ww]=sub[:hh,:ww]
    m=a>.12; q=np.where(m.any(1))[0].max()-70; m[q:]=m[q]
    d=nd.distance_transform_edt(~m); d=nd.gaussian_filter(d,9)
    L=[];v=first;g=first
    for i in range(n): L.append(v); g*=grow; v+=g
    return path(d,L,1,1,-200,-200)
N=[0]
def svg(ps,ink,op,mask='',width=1,clear=()):
    # clear: words' boxes, where the lines fade away
    N[0]+=1; o=op if isinstance(op,list) else [op]*len(ps)
    q=''.join(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="16" fill="#000"/>' for x,y,w,h in clear)
    return f'<svg class="x" style="left:0;top:0;{mask}" width="{W}" height="{H}"><defs><filter id="b{N[0]}" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="9"/></filter><mask id="m{N[0]}" maskUnits="userSpaceOnUse" x="0" y="0" width="{W}" height="{H}"><rect width="{W}" height="{H}" fill="#fff"/><g filter="url(#b{N[0]})">{q}</g></mask></defs><g mask="url(#m{N[0]})">'+''.join(f'<path d="{p}" fill="none" stroke="{ink}" stroke-width="{width}" stroke-opacity="{v:.3f}"/>' for p,v in zip(ps,o) if p)+'</g></svg>'
def t(x,y,s,size,w=500,op=1,right=False,tr=0,mid=False):
    pos=f'right:{W-x}px' if right else f'left:{x}px'; tf='transform:translateX(-50%);' if mid else ''
    return f'<div class="x" style="{pos};top:{y}px;font-size:{size}px;font-weight:{w};opacity:{op};letter-spacing:{tr}px;line-height:1.15;white-space:nowrap;{tf}{"text-align:right" if right else ""}">{s}</div>'
C={'g':'#1fd36e','y':'#ffb800','r':'#ff3b30'}
def num(x,y,f,l,c,word,right=False,big=26):
    al='right' if right else 'left'; pos=f'right:{W-x}px' if right else f'left:{x}px'
    return f'<div class="x" style="{pos};top:{y}px;text-align:{al};white-space:nowrap"><div style="font-size:{big}px;font-weight:300;letter-spacing:-.8px;line-height:1.15">{f}</div><div style="font-size:12px;font-weight:500;opacity:.66;margin-top:3px">{l}</div><div style="font-size:12px;font-weight:500;margin-top:7px"><i style="display:inline-block;width:6px;height:6px;border-radius:50%;background:{C[c]};margin-right:6px;vertical-align:1.5px"></i>{word}</div></div>'
def fig(who,m,x,y,k,extra=''):
    h,w=A[who].shape; return f'<img class="x" src="{IM[who,m]}" style="left:{x}px;top:{y}px;width:{w*k}px;height:{h*k}px;{extra}">'
def dot(x,y): return f'<div class="x" style="left:{x-4.5}px;top:{y-4.5}px;width:9px;height:9px;border-radius:50%;background:#ffd60a"></div>'
def shell(m,mid,days=True,act=(592,'Today, 44 min','Full body')):
    ink='#111' if m=='white' else '#f3f0e8'; bg='linear-gradient(#ebebea 0,#f6f6f5 22%,#fdfdfc 48%,#fdfdfc 100%)' if m=='white' else 'linear-gradient(#000,#101010 50%,#0a0a0a)'
    paper='#fdfdfc' if m=='white' else '#0a0a0a'
    s=t(50,17,'9:41',16,500)+t(24,64,'Wed&nbsp; 17 Jun',13)
    s+=f'<div class="x" style="right:22px;top:66px;width:22px;height:1.8px;background:{ink}"></div><div class="x" style="right:22px;top:74px;width:14px;height:1.8px;background:{ink}"></div>'
    y=act[0]
    a=t(24,y,act[1],12.5,500,.66)+t(23,y+16,act[2],32,300,1,False,-1.2)+f'<div class="x" style="right:24px;top:{y+2}px;height:48px;width:104px;border-radius:24px;background:#c8ff00;color:#111;font-size:12.5px;font-weight:500;letter-spacing:1.3px;display:flex;align-items:center;justify-content:center">START</div>'
    d=''
    for i,(n,k,w) in enumerate(zip('Mon Tue Wed Thu Fri Sat Sun'.split(),'d n t n a a n'.split(),['Lower','','Full','','Run','Tennis',''])):
        x=39+i*52; d+=t(x,692,n,12.5,500,1 if k=='t' else .62,mid=True)
        if k!='n': d+=f'<div class="x" style="left:{x-3.5}px;top:713px;width:7px;height:7px;box-sizing:border-box;border-radius:50%;'+{'d':f'background:{ink};opacity:.6','t':'background:#7D17F5' if m=='white' else 'background:#a45cff','a':f'border:1.3px solid {ink};opacity:.6'}[k]+'"></div>'+t(x,726,w,11.5,500,1 if k=='t' else .62,mid=True)
    tab=f'<div class="x" style="left:0;top:778px;width:390px;height:66px;background:{paper};border-top:1px solid {ink}22"></div>'+''.join(t(x,792,n,12.5,500,1 if i==0 else .55) for i,(x,n) in enumerate(((22,'Train'),(93,'Fuel'),(158,'Recover'),(248,'Plan'),(315,'Progress'))))+f'<div class="x" style="left:35px;top:815px;width:4px;height:4px;border-radius:50%;background:{ink}"></div>'
    return f'<div class="ph" style="background:{bg};color:{ink}">{mid}{s}{a}{d}{tab}</div>'
def head(*r,y=100,x=23,s=42): return ''.join(t(x,y+i*42,q,s,300,1,False,-1.9) for i,q in enumerate(r))
MASK='-webkit-mask-image:linear-gradient(#0000 40px,#000 130px,#000 480px,#0000 600px)'
HD=(6,94,166,100); DATE=(10,52,120,34)
DOTS={'male':[(237,171),(241,331),(123,319)],'female':[(238,159),(236,325),(142,309)]}
def dots(who,x,y,k):
    bx,by=(-85,75) if who=='male' else (-68,69)
    return ''.join(dot(x+(a-bx)*k,y+(b-by)*k) for a,b in DOTS[who])
def row(y): return num(24,y,'72','Charge','g','Good')+num(116,y,'5 h 50','sleep','r','Short')+num(222,y,'53','resting','g','Normal')+num(366,y,'1 of 4','sessions','g','On track',True)
FADE='-webkit-mask-image:linear-gradient(#0000 40px,#000 170px,#000 380px,#0000 520px)'
def P1(m,who='male'):
    ink='#111' if m=='white' else '#fff'; x,y,k=(-34,104,.96) if who=='male' else (-10,100,.94)
    mid=svg(hills(),ink,.2,'-webkit-mask-image:linear-gradient(#000 0,#000 380px,#0000 510px)',clear=[HD,DATE])
    mid+=fig(who,m,x,y,k,'-webkit-mask-image:linear-gradient(#000 70%,#0000 82%);')+dots(who,x,y,k)+head('Ready','to train')+row(508)
    return shell(m,mid,act=(612,'Today, 44 min','Full body'))
def P2(m,who='male'):
    ink='#111' if m=='white' else '#fff'; x,y,k=(-34,104,.96) if who=='male' else (-10,100,.94)
    ps=body(who,x,y,k,n=12,first=13,grow=1.13); op=[.5*(.86**i) for i in range(12)]
    mid=svg(ps,ink,op,FADE,clear=[HD,DATE])+fig(who,m,x,y,k,'-webkit-mask-image:linear-gradient(#000 70%,#0000 82%);')+dots(who,x,y,k)
    mid+=head('Ready','to train')+row(508)
    return shell(m,mid,act=(612,'Today, 44 min','Full body'))
def P3(m,who='male'):
    ink='#111' if m=='white' else '#fff'; x,y,k=(-56,100,1.13) if who=='male' else (-34,92,1.14)
    ps=body(who,x,y,k,n=12,first=14,grow=1.14); op=[.5*(.86**i) for i in range(12)]
    mid=svg(ps,ink,op,'-webkit-mask-image:linear-gradient(#0000 40px,#000 160px,#000 420px,#0000 570px)',clear=[HD,DATE]+[(8,222+i*88,88,66) for i in range(4)])+fig(who,m,x,y,k)+dots(who,x,y,k)
    mid+=head('Ready','to train')
    for i,a in enumerate((('72','Charge','g','Good'),('5 h 50','sleep','r','Short'),('53','resting','g','Normal'),('1 of 4','sessions','g','On track'))): mid+=num(24,218+i*88,*a)
    return shell(m,mid,act=(612,'Today, 44 min','Full body'))
css='<style>'+''.join(f"@font-face{{font-family:I;font-weight:{w};src:url(data:font/ttf;base64,{b64(R+'Fonts/Inter-'+n+'.ttf')})}}" for w,n in((300,'Light'),(500,'Medium')))+'''body{margin:0;background:#d8d5ce;font-family:I}.g{display:grid;grid-template-columns:repeat(3,390px);gap:26px 30px;padding:36px;width:1230px}.ph{position:relative;width:390px;height:844px;border-radius:44px;overflow:hidden}.x{position:absolute}.c{font-size:20px;font-weight:500;color:#111;margin:0 0 12px 6px}</style>'''
def sheet(items,out): open(out,'w').write('<meta charset=utf-8>'+css+'<div class="g" id="a">'+''.join(f'<div><div class="c">{c}</div>{h}</div>' for c,h in items)+'</div>')

def lead(y,x,l,right,x2=None): return ''
def small(x,y,f,l,c,word,right=False):
    al='right' if right else 'left'; pos=f'right:{W-x}px' if right else f'left:{x}px'
    d=f'<div style="font-size:12px;font-weight:500;margin-top:6px"><i style="display:inline-block;width:6px;height:6px;border-radius:50%;background:{C[c]};margin-right:6px;vertical-align:1.5px"></i>{word}</div>' if c else f'<div style="font-size:12px;font-weight:500;margin-top:6px;opacity:.66">{word}</div>'
    return f'<div class="x" style="{pos};top:{y}px;text-align:{al};white-space:nowrap"><div style="font-size:21px;font-weight:300;letter-spacing:-.6px;line-height:1.15">{f}</div><div style="font-size:12px;font-weight:500;opacity:.66;margin-top:3px">{l}</div>{d}</div>'
B={'male':(-57,98,.90),'female':(-34,96,.88)}
# neck, head, arm, chest: in the picture's own points
SP={'male':[(192,246),(238,183),(140,348),(228,348)],'female':[(192,246),(238,180),(152,348),(230,348)]}
def P(m,who,lines=True):
    ink='#111' if m=='white' else '#fff'; x,y,k=B[who]
    sp=SP[who]
    clear=[HD,DATE,(12,232,80,62),(290,172,90,66),(12,334,86,62),(300,334,80,62)]
    mid=svg(hills(),ink,.19,'-webkit-mask-image:linear-gradient(#000 0,#000 380px,#0000 505px)',clear=clear) if lines else ''
    mid+=fig(who,m,x,y,k)+''.join(dot(*q) for q in sp)+head('Ready','to train')
    mid+=num(24,231,'72','Charge','g','Good')+num(366,168,'5 h 50','sleep','r','Short',True)+num(24,333,'1 of 4','sessions','g','On track')+num(366,333,'53','resting','g','Normal',True)
    mid+=small(24,514,'1,160','calories left','g','On track')+small(130,514,'82 g','protein','y','A bit behind')+small(236,514,'1.4 L','water','g','On track')+small(366,514,'65.5 kg','weight','','',True)
    return shell(m,mid,act=(616,'Today, 44 min','Full body'))
if __name__=='__main__':
    sheet([('White, for you',P('white','male')),('White, for her',P('white','female')),('Black',P('black','male'))],'b.html')
