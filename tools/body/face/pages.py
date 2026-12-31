import os; R0=os.path.join(os.path.dirname(os.path.abspath(__file__)),'..'); __file__=os.path.join(R0,'train-page.py')
exec(open(__file__).read().split("if __name__")[0])
G='linear-gradient(177deg,#fff 0,#f6f5f4 30%,#e2e0df 46%,#b3b0ae 53%,#5e5b5a 59%,#232222 64%,#0b0b0b 72%,#050505 100%)'
def wt(h): return f'<div style="color:#f3f0e8">{h}</div>'
def numq(x,y,f,l,word=None,c='y',right=False,big=26):
    al='right' if right else 'left'; pos=f'right:{W-x}px' if right else f'left:{x}px'
    d='' if not word else f'<div style="font-size:12px;font-weight:500;margin-top:7px"><i style="display:inline-block;width:6px;height:6px;border-radius:50%;background:{C[c]};margin-right:6px;vertical-align:1.5px"></i>{word}</div>'
    return f'<div class="x" style="{pos};top:{y}px;text-align:{al};white-space:nowrap"><div style="font-size:{big}px;font-weight:300;letter-spacing:{-.03*big}px;line-height:1.15">{f}</div><div style="font-size:12px;font-weight:500;opacity:.66;margin-top:3px">{l}</div>{d}</div>'
def page(who,mid,low,ay=616,days=True):
    ink='#111'
    s=t(50,17,'9:41',16,500)+t(24,64,'Wed&nbsp; 17 Jun',13)+f'<div class="x" style="right:22px;top:66px;width:22px;height:1.8px;background:{ink}"></div><div class="x" style="right:22px;top:74px;width:14px;height:1.8px;background:{ink}"></div>'
    a=t(24,ay,'Today · 44 min',12.5,500,.66)+t(23,ay+16,'Full body',32,300,1,False,-1.2)+f'<div class="x" style="right:24px;top:{ay+2}px;height:48px;width:104px;border-radius:24px;background:#c8ff00;color:#111;font-size:12.5px;font-weight:500;letter-spacing:1.3px;display:flex;align-items:center;justify-content:center">START</div>'
    d=''
    for i,(n,k,w) in enumerate(zip('Mon Tue Wed Thu Fri Sat Sun'.split(),'d n t n a a n'.split(),['Lower','','Full','','Run','Tennis',''])):
        x=39+i*52; d+=t(x,692,n,12.5,500,1 if k=='t' else .62,mid=True)
        if k!='n': d+=f'<div class="x" style="left:{x-3.5}px;top:713px;width:7px;height:7px;box-sizing:border-box;border-radius:50%;'+{'d':'background:#fff;opacity:.6','t':'background:#fff','a':'border:1.3px solid #fff;opacity:.6'}[k]+'"></div>'+t(x,726,w,11.5,500,1 if k=='t' else .62,mid=True)
    tab='<div class="x" style="left:0;top:778px;width:390px;border-top:1px solid #fff3"></div>'+''.join(t(x,792,n,12.5,500,1 if i==0 else .55) for i,(x,n) in enumerate(((22,'Train'),(93,'Fuel'),(158,'Recover'),(248,'Plan'),(315,'Progress'))))+'<div class="x" style="left:35px;top:815px;width:4px;height:4px;border-radius:50%;background:#fff"></div>'
    return f'<div class="ph" style="background:{G};color:{ink}">{mid}{s}{wt(low+a+d+tab)}</div>'
def ground(clear): return svg(hills(),'#111',.17,'-webkit-mask-image:linear-gradient(#000 0,#000 380px,#0000 505px)',clear=[HD,DATE]+clear)
FM='-webkit-mask-image:linear-gradient(#000 0,#000 56%,#0000 82%)'
def f(who,x,y,k): return fig(who,'white',x,y,k,FM)
# 1: all of it, but a word only where something is off, and each dot on the body's edge beside its number
def one(who='male'):
    x,y,k=B[who]; x-=8; D_=[(222,170),(192,246),(142 if who=='male' else 153,346),(226,346)]
    m=ground([(12,232,80,50),(300,162,90,62),(12,332,86,50),(320,332,70,50)])+f(who,x,y,k)+''.join(dot(*q) for q in D_)+head('Ready','to train')
    m+=numq(24,231,'72','Charge')+numq(366,161,'5 h 50','sleep','A bit short',right=True)+numq(24,331,'1 of 4','sessions')+numq(366,331,'53','resting',right=True)
    return page(who,m,numq(24,530,'1,160','calories left',big=21)+numq(172,530,'82 g','protein',big=21)+numq(366,530,'1.4 L','water',big=21,right=True))
# 2: three about the body; food is one line; sessions are the week row's
def two(who='male',sh=0):
    x,y,k=(-90,96,.98) if who=='male' else (-62,94,.96)
    m=ground([(272,248,110,66),(12,262,80,50),(300,372,84,50)])+f(who,x,y,k)+head('Ready','to train')
    D_=[(228,166),(150 if who=='male' else 158,290),(238 if who=='male' else 236,388)]
    m+=''.join(dot(*q) for q in D_)
    m+=numq(24,272,'72','Charge',big=30)+numq(366,246,'5 h 50','sleep','A bit short',right=True,big=30)+numq(366,372,'53','resting',right=True,big=30)
    return page(who,m,t(24,548,'1,160 calories left · 82 g protein',13,500,.8))
# 3: one number and why; tap a dot for the others
def three(who='male'):
    x,y,k=(-56,92,1.04) if who=='male' else (-24,90,1.02)
    m=ground([(12,262,110,90)])+f(who,x,y,k)+head('Ready','to train')
    D_=[(274,168),(222,282),(275,376)] if who=='male' else [(274,168),(222,282),(276,376)]
    m+=''.join(dot(*q) for q in D_)
    m+=numq(24,258,'72','Charge','Good','g',big=52)
    return page(who,m,t(24,548,'A short night, but you’re recovered.',13,500,.8))
def now(who='male'):
    i=b64('now.png'); return f'<div class="ph"><img src="data:image/png;base64,{i}" style="width:390px"></div>'
sheet([('1  Tidied',one()),('2  Three',two()),('3  One',three())],'p1.html')
sheet([('Now',now()),('1  Tidied, for her',one('female')),('2  Three, for her',two('female'))],'p2.html')
def face(src,who,lab):
    # the head alone, large
    a={'male':(640,36),'female':(604,38)}[who]; k=.72
    return f'<div class="ph" style="height:390px;background:linear-gradient(#fff,#efeeec)"><img class="x" src="{src}" style="left:{-a[0]*k*1.25+20}px;top:{-a[1]*k*1.25+24}px;width:{(1500 if who=="male" else 1300)*k*1.25}px"></div>'
old=lambda w:'data:image/png;base64,'+b64(f'{R0}/../../native/App/Resources/Body/front-{w}-white.png')
sheet([('Face now',face(old('male'),'male','')),('New face',face(IM['male','white'],'male','')),('New face, for her',face(IM['female','white'],'female',''))],'fc.html')
