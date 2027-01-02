"""lit.py still|film: the rendered figures to the app's own picture: the crown and mouth eased, softer and smokier lower down,
gone before the waist. Colours times cover. On White the page's own colour is put on by film.py."""
import sys,glob,os,numpy as np,cv2
from multiprocessing import Pool
cv2.setNumThreads(1)
ss=lambda p,q,v:(lambda t:t*t*(3-2*t))(np.clip((v-p)/(q-p),0,1))
def tone(f,dark,near=1.):   # near: 1 at the profile, where the crown's and the mouth's own places are right
    a=cv2.imread(f,-1).astype('f4')/65535; a=a[...,[2,1,0,3]]; A=a[...,3:]; C=a[...,:3]*A; H,W=A.shape[:2]; u=H/1845; row=np.arange(H)[:,None,None]/u; col=np.arange(W)[None,:,None]/u; y=row/1400
    G=lambda q,s:(lambda r:r if r.ndim==3 else r[...,None])(cv2.GaussianBlur(q,(0,0),max(s*u,.3)))
    lm=0
    if not dark:   # as it turns in, the whole head's outline is eased
        h=near*np.maximum(1-ss(230,400,row),ss(725,765,col)*(1-ss(372,400,row)))+(1-near)*.9*(1-ss(640,900,row)); e=np.clip(1.5*G(1-A,9)+.5*G(1-A,27),0,1); l=C.mean(-1,keepdims=True)/np.maximum(A,1e-3)
        t=np.minimum(l,1)*(1-.75*e)*.80; C=C*(1-h)+C*t/np.maximum(l,1e-3)*h
        lm=near*ss(700,750,col)*ss(425,458,row)*(1-ss(580,615,row)); l=C.mean(-1,keepdims=True)/np.maximum(A,1e-3); t=.55*(1-np.exp(-l/.55))*(1-.6*np.clip(1.7*G(1-A,6),0,1)); C=C*(1-lm)+C*t/np.maximum(l,1e-3)*lm
    g=lambda q,s:G(q,s*1.4); q=np.concatenate([C,A],2); w=ss(.40,.95,y)*1.9; lv=[q,g(q,4),g(q,12)]; o=sum(v*np.clip(1-np.abs(w-n),0,1) for n,v in enumerate(lv)); C,A=o[...,:3],o[...,3:]
    l=C.mean(-1,keepdims=True)/np.maximum(A,1e-3); low=(1-near)*ss(640,900,row)+near*ss(230,400,row) if not dark else 1
    b=(1-lm)*low*ss(.55,1.,l)*ss(.0,.35,g(1-A,10)); A2=A*(1-(0 if dark else .30)*b); C=C*A2/np.maximum(A,1e-3)
    o=np.concatenate([np.minimum(C,A2),A2],2)*(1-ss(.66,1.02,y)); Y=262+.56*row; return o*(1-np.clip((Y-985)/85,0,1))
def one(j):
    f,out,dark,near=j; np.save(out,np.rint(tone(f,dark,near).clip(0,1)*255).astype('u1'))
if __name__=='__main__':
    J=[]
    if sys.argv[1]=='still': J=[(f'{a}.png',f'film/lit/{w}-{i}-still.npy',i=='black',1.) for a,w,i in(('ew','male','white'),('ek','male','black'),('fw','female','white'),('fk','female','black'))]
    else:
        for f in sorted(glob.glob('film/raw/*.png')):
            n=os.path.basename(f)[:-4]; k=int(n[-2:]); J.append((f,f'film/lit/{n}.npy','black' in n,float(ss(30,46,k))))
    with Pool(int(os.environ.get('P','2'))) as p: p.map(one,J)
