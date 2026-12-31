# The figure in the warm tone of the owner's picture: brown-black head, taupe body lightening evenly from the neck, solid further down.
import numpy as np
from PIL import Image
from scipy import ndimage as nd
import os; R=os.path.join(os.path.dirname(os.path.abspath(__file__)),'../../native/App/Resources/Body/')
FADE={'male':(.42,.57,.72,.94),'female':(.36,.50,.64,.84)}
CHIN={'male':(412,280),'female':(None,None)}
def lum(a): return a@np.array([.3,.59,.11])
def grade(who,mode,chin,head):
    a=np.asarray(Image.open(f'{R}front-{who}-{mode}.png').convert('RGBA')).astype(float); H,W=a.shape[:2]
    f=np.interp((np.arange(H)+.5)/H,FADE[who],(1,.733,.333,0)); al=a[...,3]/255/np.maximum(f,.04)[:,None]; al=np.clip(al,0,1); q=int(H*.63); ma,mc=al[q-60:q].mean(0),a[q-60:q,:,:3].mean(0); t=np.clip((np.arange(H)-(q-170))/140,0,1); t=t*t*(3-2*t)
    al=al*(1-t[:,None])+ma*t[:,None]; a[...,:3]=a[...,:3]*(1-t[:,None,None])+mc*t[:,None,None]
    L=lum(a[...,:3]); w=(al>.3)*1.; rows=np.arange(H)
    den=nd.gaussian_filter(w,60)+1e-4; base=nd.gaussian_filter(L*w,60)/den; det=np.where(w>0,L-base,0)
    u=(rows-chin)/head
    if mode=='white': T=np.interp(u,[-1.2,-.1,.21,.39,.64,.9,1.16,1.42,1.67,1.85,2.06,2.5],[19,26,46,72,94,106,124,148,173,190,209,235])
    else: T=np.interp(u,[-1.2,-.1,.21,.39,.64,.9,1.16,1.42,1.67,2.06,2.5],[42,48,62,80,96,98,88,72,54,34,20])
    body=np.clip((u-.05)/.45,0,1)[:,None]; keep=1-body
    out=keep*(L*.92+ (4 if mode=='white' else 0))+body*(T[:,None]+det*1.05)
    # light wraps the body's edges, most on the chest's side
    e=nd.gaussian_filter(np.where(al>.5,1.,0),34); xs=np.arange(W)[None,:]; m=(al>.5); l=np.where(m.any(1),m.argmax(1),0)[:,None]; r=np.where(m.any(1),W-1-m[:,::-1].argmax(1),1)[:,None]
    side=np.clip((xs-l)/np.maximum(r-l,1),0,1)
    wrap=np.clip((1-e)*1.3,0,1)*(.45+.75*side)
    out=out+body*wrap*((235-out) if mode=='white' else -out*.5)
    out=np.clip(out,0,250)
    # warm: his red sits 10 to 13 over his blue in the dark, none by the mist
    warm=np.interp(out,[0,60,130,175,210],[5.5,6.5,6,2,0]) if mode=='white' else np.interp(out,[0,60,130,255],[5,6,6,3])
    rgb=np.stack([out+warm*.95,out-warm*.25,out-warm*.55],-1)
    fade=np.interp(u,[-9,1.25,1.7,2.2,2.75],[1,1,.8,.34,0])
    n=np.random.default_rng(1).random((H,W)); A=np.clip(np.floor(al*fade[:,None]*255+n*(al>0)),0,255)
    o=np.dstack([np.clip(rgb+n[...,None]*.9,0,255),A]); o[A==0]=0
    return Image.fromarray(o.astype('u1'))
if __name__=='__main__':
    for who in('male','female'):
        a=np.asarray(Image.open(f'{R}front-{who}-white.png').convert('RGBA'))[...,3]>128; H=a.shape[0]
        top=np.where(a.any(1))[0].min(); right=np.array([a.shape[1]-1-r[::-1].argmax() if r.any() else 0 for r in a])
        # under the chin the front edge steps back furthest
        s=right[top+150:top+420]; chin=top+150+int(np.argmin(np.convolve(np.diff(s.astype(float)),np.ones(9),'same')))
        print(who,H,top,chin,chin-top)
        for mode in('white','black'): grade(who,mode,chin,chin-top).save(f'w-{who}-{mode}.png')
