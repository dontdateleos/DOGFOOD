"""tabs-glow.py <Plan screenshot>: the other tabs in Studio Black with a glow in place of the solid top, drawn from screenshots."""
import numpy as np,sys,os
from PIL import Image,ImageDraw,ImageFont
plan=sys.argv[1]
H,W=1688,780; yy,xx=np.mgrid[0:H,0:W].astype('f4'); base=np.array([13,13,13],'f4'); CUT=1352
def glow(c,x,y,rx=430,ry=430,k=.62): g=np.exp(-((xx-x)/rx)**2-((yy-y)/ry)**2)[...,None]; return base+(np.array(c,'f4')-base)*g*k
def redo(p,name,c):
    p=p.astype('f4'); b=np.median(p[:,2:12],1)[:,None]; g=glow(c,430,640,460,430)
    d=p-b; up=np.clip((d/np.maximum(255-b,1)).max(-1),0,1); dn=np.clip(-d.sum(-1)/np.maximum((b-14).sum(-1),1),0,1); lit=b.max(-1)>70
    # the words on the colour are dark on two tabs: light here
    darkw=name in('Fuel','Plan'); dark=(d.sum(-1)<0)&lit&darkw; up=np.where(lit&darkw&(name=='Plan')&(d.sum(-1)<90),0,up); m=np.where(dark,dn,up)
    m=np.where((m<.06),0,m)[...,None]; col=np.where(m>0,(p-b*(1-m))/np.maximum(m,.02),0)
    col=np.where(dark[...,None],np.array([242,240,236],'f4'),col)
    if name=='Plan':
        t=(yy>524)&(yy<1010)&dark; col=np.where(t[...,None],np.array([169,252,79],'f4'),col)
    # coloured things lower down and the status bar's battery stay as they are
    if name=='Fuel':
        r=np.hypot(xx-628,yy-522); k=np.clip(33.8-r,0,1)[...,None]; m=m*(1-k)+k; col=col*(1-k)+p*k
    o=g*(1-m)+col.clip(0,255)*m
    return o.clip(0,255).astype('u1')
S=[('Fuel','../r11/i/tipfuel-black.img',(190,62,14)),('Recover','../r11/i/tiprecover-black.img',(30,84,190)),('Plan',plan,(70,130,20)),('Progress','../r11/i/tipprogress-black.img',(150,30,170))]
f=ImageFont.truetype('/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf',26)
w,h=430,int((CUT-70)*430/780); s=Image.new('RGB',(4*(w+20)+20,2*(h+64)+16),'#8b8b90'); d=ImageDraw.Draw(s)
for i,(n,p,c) in enumerate(S):
    a=np.asarray(Image.open(p).convert('RGB'))
    for j,(t,im) in enumerate(((n+' now',a),(n+' like 3',redo(a,n,c)))):
        x,y=20+i*(w+20),12+j*(h+64); d.text((x,y+8),t,font=f,fill='white'); s.paste(Image.fromarray(im).crop((0,70,W,CUT)).resize((w,h),Image.LANCZOS),(x,y+46))
s.save('tabs-dark.png')
