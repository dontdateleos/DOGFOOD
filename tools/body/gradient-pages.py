# Drawings of the five first screens as full gradients. Run train-tone.py first, in the same folder; writes g.html there.
import os; exec(open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'train-page.py')).read().split("if __name__")[0])
# deep, own colour, light, pale: the whole page, with a soft bloom of light part way down
G={'train':('#3d0f9e','#7D17F5','#a98cf6','#e6def8','#c9a6ff'),'fuel':('#d2341a','#FF5A1F','#ffa05c','#ffe0bd','#ffc27a'),
   'recover':('#1d49b8','#3F8CF6','#93c1f7','#dce9f5','#a8d8ff'),'plan':('#5fae2c','#A9FC4F','#cdf795','#f1f8d6','#f4ff9a'),'track':('#8a1cb8','#D739EE','#f290dc','#fbdcdf','#ffb0c8')}
def bg(t): a,b,c,d,e=G[t]; return f'radial-gradient(120% 34% at 78% 50%,{e}cc 0,{e}00 100%),radial-gradient(90% 30% at 10% 30%,{b} 0,{b}00 100%),linear-gradient(172deg,{a} 0,{b} 30%,{c} 60%,{d} 88%)'
def tabs(ink,on): return ''.join(t(x,792,n,12.5,500,1 if n==on else .6) for x,n in ((22,'Train'),(93,'Fuel'),(158,'Recover'),(248,'Plan'),(315,'Progress')))+f'<div class="x" style="left:{dict(Train=35,Fuel=104,Recover=180,Plan=259,Progress=340)[on]}px;top:815px;width:4px;height:4px;border-radius:50%;background:{ink}"></div>'
def wrap(tab,on,h,line,body,nums,k,title,btn,topink='#fff'):
    top=t(50,17,'9:41',16,500)+t(24,64,'Wed&nbsp; 17 Jun',13)+f'<div class="x" style="right:22px;top:66px;width:22px;height:1.8px;background:{topink}"></div><div class="x" style="right:22px;top:74px;width:14px;height:1.8px;background:{topink}"></div>'+head(*h)+t(25,192,line,13.5,500,.92)
    act=t(24,662,k,12.5,500,.7)+t(23,678,title,30,300,1,False,-1.2)+f'<div class="x" style="right:24px;top:664px;height:48px;padding:0 27px;border-radius:24px;background:#c8ff00;color:#111;font-size:12.5px;font-weight:500;letter-spacing:1.3px;display:flex;align-items:center">{btn}</div>'
    lines=svg(hills({'fuel':1,'recover':2,'plan':3,'track':4}[tab]),topink,.16,'-webkit-mask-image:linear-gradient(#000 0,#000 60%,#0000 90%)',clear=[HD,DATE,(10,186,260,28)])
    return f'<div class="ph" style="background:{bg(tab)};color:#111">{lines}<div style="color:{topink}">{top}{body}</div>{nums}{act}{tabs("#111",on)}</div>'
def area(v):
    n=len(v); X=[24+i*342/(n-1) for i in range(n)]; Y=[500-q*2.5 for q in v]; d=f'M{X[0]} {Y[0]}'
    for i in range(1,n): m=(X[i-1]+X[i])/2; d+=f'C{m} {Y[i-1]} {m} {Y[i]} {X[i]} {Y[i]}'
    return f'<svg class="x" style="left:0;top:0" width="390" height="844"><defs><linearGradient id="a{n}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff" stop-opacity=".6"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></linearGradient></defs><path d="{d}L366 530L24 530Z" fill="url(#a{n})"/><path d="{d}" fill="none" stroke="#fff" stroke-width="2"/><circle cx="{X[-1]}" cy="{Y[-1]}" r="5" fill="{C["g"]}"/></svg>'
def tank(x,p): return f'<div class="x" style="left:{x}px;top:236px;width:106px;height:290px;border-radius:28px;background:#ffffff40;overflow:hidden"><div style="position:absolute;left:0;right:0;bottom:0;height:{p}%;background:linear-gradient(#fff,#ffffffb0)"></div></div>'
def tiles():
    s=''
    for c,w in enumerate(('dddd','ddd','dnaa','aaaa','aaa')):
        for r,q in enumerate(w):
            rad=['2px','2px 54px 2px 2px','2px 2px 2px 54px','54px 2px 2px 2px'][r%4]; s+=f'<div class="x" style="left:{24+c*71}px;top:{238+r*58}px;width:54px;height:54px;border-radius:{rad};background:{dict(d="#111",n="#fff",a="#1111111f")[q]}"></div>'
        s+=f'<div class="x" style="left:{24+c*71}px;top:488px;font-size:12px;font-weight:500">{["Week 1","Week 2","Now","Week 4","Easy"][c]}</div>'
    return s
def cen(y,f,l,c,w): return f'<div class="x" style="left:195px;transform:translateX(-50%);top:{y}px;text-align:center;white-space:nowrap"><div style="font-size:26px;font-weight:300;letter-spacing:-.8px;line-height:1.15">{f}</div><div style="font-size:12px;font-weight:500;opacity:.7;margin-top:3px">{l}</div>'+(f'<div style="font-size:12px;font-weight:500;margin-top:7px"><i style="display:inline-block;width:6px;height:6px;border-radius:50%;background:{C[c]};margin-right:6px;vertical-align:1.5px"></i>{w}</div>' if c else '')+'</div>'
def three(a,b,c): return num(24,560,*a)+cen(560,*b)+num(366,560,*c,True)
fuel=wrap('fuel','Fuel',('1,160','calories left'),'840 of 2,000 eaten.',tank(24,58)+tank(142,46)+tank(260,62),num(24,550,'82 g','of 140 protein','y','A bit behind')+num(142,550,'108 g','of 234 carbs','g','On track')+num(260,550,'1.4 L','of 2.3 water','g','On track'),'Lunch','What did you eat?','LOG','#111')
rec=wrap('recover','Recover',('Good','to go'),'A bit above your normal.',area([48,56,50,63,58,66,78]),three(('72','Charge','g','Good'),('58','sleep, 5 h 50','r','Short'),('53','resting','g','Normal')),'Tonight','Bed by 22:35','REMIND ME')
plan=wrap('plan','Plan',('Week 3','of 5'),'Next: Full body, today.',tiles(),three(('120 kg','Back squat','g','On track'),('3 / 5','Deep squat','',''),('65.5','kg','g','On track')),'This week','4 sessions','PLAN','#111')
trk=wrap('track','Progress',('Charge','is up 9'),'Against the four weeks before.',area([30,38,34,46,40,52,47,60,54,50,63,58,70,66,80]),three(('72','today','g','Good'),('64','average','g','Good'),('1 of 4','sessions','g','On track')),'Muscles','Chest needs 4 sets','SEE')
import re
tr=P('white','male')
a=tr.index('background:linear-gradient'); b=tr.index(';color:',a); full=tr[:a]+'background:'+bg('train')+tr[b:]
k=full.rindex('<div class="x" style="left:0;top:778px'); e=full.index('</div>',k)+6; full=full[:k]+full[e:]
full=full.replace("background:#7D17F5","background:#111")
# White words on the deep half, black on the pale half.
def ink(m):
    y=re.search(r'top:(-?[\d.]+)px',m.group(0)); 
    if not y or float(y.group(1))>=500: return m.group(0)
    q=m.group(0).replace('background:#111','background:#fff')
    return re.sub(r'(?<![-\w])color:#[0-9a-fA-F]+;?','',q)[:-1]+';color:#fff"'
full=re.sub(r'<div class="x" style="[^"]*"',ink,full)
full=re.sub(r'stroke="#111"','stroke="#fff"',full,1)
sheet([('Train, in violet',full),('Fuel',fuel),('Recover',rec),('Plan',plan),('Progress',trk),('Train, kept white',P('white','male'))],'g.html')
