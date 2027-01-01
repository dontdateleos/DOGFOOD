import numpy as np
from PIL import Image
for i in(0,1):
    a=np.asarray(Image.open(f'bod-bicep_curl-side-{i}.png')).astype(float); g=np.clip((a[...,1]-a[...,2])/120,0,1)[...,None]; a[...,:3]=a[...,:3]*(1-g)+np.clip(a[...,:3]*1.5+8,0,255)*g; Image.fromarray(a.astype('u1')).save(f'lit{i}.png')
import k6,base64,io,re
import numpy as np
from PIL import Image
t,L,btn,HL=k6.t,k6.L,k6.btn,k6.HL
U='font-family:U;'
def u(x,y,s,z,right=False,op=1,w=400,mid=False): 
    pos=f'right:{390-x}px' if right else f'left:{x}px'
    return f'<div class="x" style="{pos};top:{y}px;font-family:U;font-size:{z}px;font-weight:{w};letter-spacing:{-.03*z:.2f}px;line-height:1.08;opacity:{op};white-space:nowrap;{"transform:translateX(-50%);" if mid else ""}">{s}</div>'
def para(x,y,w,s,z=15,op=1,lh=1.45): return f'<div class="x" style="left:{x}px;top:{y}px;width:{w}px;font-size:{z}px;font-weight:500;line-height:{lh};opacity:{op};white-space:normal">{s}</div>'
W={'fuel':'#e2430f 0,#ff5a1f 20%,#ffb26b 58%,#ffd9ae 80%,#fde3c6 100%','rec':'#2a63d6 0,#4a95f8 14%,#9bcbfc 60%,#cfe1f5 82%,#dde8f4 100%','pro':'#8719ae 0,#d739ee 22%,#f894d2 56%,#fbcfdc 80%,#fadcdd 100%','plan':'#64ae2e 0,#a9fc4f 28%,#e2fb8c 60%,#eef6d0 100%','set':'#e8e6df 0,#e8e6df 100%','log':'#0a0414 0,#210e4a 40%,#4f2c9a 80%,#6f4bc0 100%'}
def page(bg,inner,ink='#111',tab=None,top=None,lines=.07):
    i=k6.svg(k6.hills(3),ink,lines) if lines else ''
    top=ink if top is None else top
    s=f'<div style="color:{top}">'+t(50,17,'9:41',16,500)+'</div>'
    if tab is not None:
        names=((22,'Train'),(93,'Fuel'),(158,'Recover'),(248,'Plan'),(315,'Progress')); xs=(35,105,182,261,341)
        s+=L(0,778,390,0,f'border-top:1px solid {ink}22')+''.join(t(x,792,n,12.5,500,1 if j==tab else .55) for j,(x,n) in enumerate(names))+L(xs[tab],815,4,4,f'border-radius:50%;background:{ink}')
    return k6.big(f'<div class="ph" style="background:linear-gradient(176deg,{W[bg]});color:{ink}">{i}{inner}{s}</div>')
def menu(c): return L(346,66,22,1.8,f'background:{c}')+L(354,74,14,1.8,f'background:{c}')
def rule(y,c='#1113',x=24,w=342): return L(x,y,w,0,f'border-top:1px solid {c}')
def row(y,a,b,c='',h=64,col='#1113',chev=True,z=18):
    s=rule(y,col)+t(24,y+(h-z*1.15)/2-(8 if c else 0),a,z,500)+(t(24,y+h/2+6,c,13,500,.66) if c else '')
    return s+(t(346 if chev else 366,y+(h-17)/2,b,14,500,.75,right=True) if b else '')+(chv(y+h/2) if chev else '')
def chv(y,x=360,d=45): return L(x-5,y-4,7,7,f'border-top:1.6px solid;border-right:1.6px solid;transform:rotate({d}deg)')
def im(p,x,y,w,h=None,st=''): 
    b=base64.b64encode(open(p,'rb').read()).decode(); return f'<img class="x" src="data:image/png;base64,{b}" style="left:{x}px;top:{y}px;width:{w}px;{st}">'
def dot(c,x,y,z=9): return L(x-z/2,y-z/2,z,z,f'border-radius:50%;background:{c};box-shadow:0 0 0 1.5px #fff')
G,Y,R='#1fd36e','#ffb800','#ff3b30'
def pill(x,y,s,on=False,ink='#111',h=40,w=None,z=14): return f'<div class="x" style="left:{x}px;top:{y}px;height:{h}px;{f"width:{w}px;justify-content:center;" if w else ""}padding:0 {0 if w else 18}px;border-radius:{h/2}px;box-sizing:border-box;display:flex;align-items:center;font-size:{z}px;font-weight:500;white-space:nowrap;{"background:"+ink+";color:"+("#fff" if ink=="#111" else "#111") if on else "border:1px solid #1116"}">{s}</div>'
# 1 muscles as the body
tabs=lambda:t(24,64,'Trends',13,500,.7)+t(84,64,'Muscles',13)+L(84,84,49,1.6,'background:#fff')+menu('#fff')
def body(x=-8,y=190,w=560): return im('lit0.png',x,y,w)
def lab(y,n,name,w): return u(24,y,n,30)+f'<div class="x" style="left:24px;top:{y+36}px;font-family:U;font-size:14px;font-weight:500">{name}</div>'+t(24,y+56,w,12,500,.72)
mus=page('pro','<div style="color:#fff">'+tabs()+u(23,98,'5 of 12',42)+u(23,140,'on target',42)+'</div>'+body(-10,178,600)
  +lab(222,'12','Chest','10 to 16 sets')+lab(322,'14','Quads','10 to 16 sets')+lab(422,'9','Shoulders','8 to 14 sets')
  +t(24,606,'Short this week',13,500,.72)+u(23,626,'Back',34)+t(24,672,'4 sets to go',13,500,.72)
  +t(24,728,'Drag to turn. Tap a muscle.',13,500,.72),tab=4,top='#fff')
def mus2():
    s='<div style="color:#fff">'+tabs()+u(23,98,'Chest',42)+t(25,148,'12 sets this week. On target.',14,500)+'</div>'
    s+=im('lit1.png',-120,180,720,st='-webkit-mask-image:linear-gradient(#000 290px,#0000 345px)')+"" 
    y=520
    s+=L(24,y+20,342,6,'border-radius:3px;background:#1112')+L(24+342*10/22,y+20,342*6/22,6,'background:#11111140')+L(24+342*12/22-1.5,y+12,3,22,'border-radius:2px;background:#111')
    s+=t(24+342*10/22,y+32,'10',12,500,.7)+t(24+342*16/22,y+32,'16',12,500,.7,mid=True)
    for i,(a,b) in enumerate((('Bench press','8 sets'),('Push-up','3 sets'),('Overhead press','1 set'))): s+=row(y+60+i*46,a,b,h=46,col='#1112',chev=False,z=16)
    return page('pro',s,tab=4,top='#fff')
# 2 one set at a time
def logone():
    s='<div style="color:#fff">'+L(16,56,40,40,'border-radius:50%;border:1px solid #fff6;box-sizing:border-box')+chv(76,40,-135)+t(195,68,'Full body',15,500,1,mid=True)+t(366,68,'18:20',15,500,1,right=True)
    for i in range(4): s+=L(24+i*87,112,81,3,f'border-radius:2px;background:#fff;opacity:{1 if i==0 else .28}')
    s+=u(23,136,'Back squat',38)+t(25,184,'Set 2 of 4 · aim for 3 to 6',14,500,.8)
    s+=u(23,250,'107.5',104)+u(234,308,'kg',30,op=.8)+u(23,372,'5',104)+u(92,430,'reps',30,op=.8)
    for y in(276,398): s+=L(326,y,40,40,'border-radius:50%;border:1px solid #fff6;box-sizing:border-box;background:linear-gradient(#fff,#fff) center/14px 1.5px no-repeat,linear-gradient(#fff,#fff) center/1.5px 14px no-repeat')+L(326,y+48,40,40,'border-radius:50%;border:1px solid #fff6;box-sizing:border-box;background:linear-gradient(#fff,#fff) center/14px 1.5px no-repeat')
    s+=rule(520,'#fff3')+t(24,536,'Set 1',14,500,.66)+t(366,536,'107.5 kg × 5',14,500,1,right=True)+rule(570,'#fff3')+t(24,586,'Last time',14,500,.66)+t(366,586,'105 kg × 5',14,500,.66,right=True)+rule(620,'#fff3')
    s+='</div>'+L(24,664,342,60,'border-radius:30px;background:#c8ff00;color:#111;font-size:14px;font-weight:500;letter-spacing:1.4px;display:flex;align-items:center;justify-content:center','LOG SET')
    return page('log',s+'<div style="color:#fff">'+t(24,750,'How to',14,500,.85)+t(195,750,'Swap',14,500,.85,mid=True)+t(366,750,'All sets',14,500,.85,right=True)+'</div>',ink='#fff',lines=.09)
# 3 charge as a sentence
def why():
    s='<div style="color:#fff">'+L(16,56,40,40,'border-radius:50%;border:1px solid #fff8;box-sizing:border-box')+chv(76,40,-135)
    s+=u(22,122,'12',112)+dot(R,124,222)+t(136,212,'Low',15,500)+'</div>'
    s+=f'<div class="x" style="left:24px;top:292px;width:342px;font-family:U;font-size:29px;font-weight:400;letter-spacing:-.8px;line-height:1.24;white-space:normal">A heavy week took <b style="font-weight:600">17</b>, sore muscles <b style="font-weight:600">9</b>, and weaker sessions <b style="font-weight:600">8</b>. Nothing has put it back yet.</div>'
    y=478; x=24
    for n,a in((17,'.95'),(9,'.62'),(8,'.42'),(4,'.24')):
        w=342*n/38-3; s+=L(x,y,w,44,f'border-radius:10px;background:#111;opacity:{a}'); s+=t(x,y+54,{17:'Training 17',9:'Sore 9',8:'Sessions 8',4:'Other 4'}[n],12,500,.75); x+=w+4
    s+=row(566,'What would help','An easy day',h=60,col='#1112',z=17)+row(626,'Tomorrow','About 51',h=60,col='#1112',z=17)+row(686,'How Charge works','',h=60,col='#1112',z=17)
    return page('rec',s,tab=2,top='#fff')
# 4, 5 rows under the first screen
def under(tabname,tab,bg,rows,opened=None):
    s='<div style="color:#fff">'+t(24,62,tabname,17,500)+'</div>'+rule(96,'#fff3',0,390); y=104
    for i,(a,b,c) in enumerate(rows):
        if i==opened[0]:
            s+=row(y,a,'',c,h=74,col='#0000',chev=False)+chv(y+34,360,135)+opened[1](y+74); y+=74+opened[2]
        else: s+=row(y,a,b,c,h=74,col='#1112'); y+=74
    s+=rule(y,'#1112')
    return page(bg,s,tab=tab,top='#fff')
def sleepopen(y):
    s=''; x=24
    for n,h in((12,40),(8,64),(22,28),(10,58),(18,36),(8,64),(14,46),(8,28)): w=342*n/100-2; s+=L(x,y+72-h,w,h,'border-radius:6px;background:#111;opacity:'+('.9' if h>55 else '.5' if h>40 else '.28')); x+=w+2
    return s+t(24,y+84,'23:10',12,500,.7)+t(366,y+84,'06:20',12,500,.7,right=True)+t(24,y+110,'Deep 1 h 05 · REM 1 h 20',14,500)+t(366,y+110,'Edit',14,500,1,right=True)
recov=under('Recover',2,'rec',[('Last night','7 h','45 min short'),('What took most','Training load','A heavy week'),('What would help','An easy day','Keep today light'),('Left knee','4 out of 10','30 days ago'),('This week','Average 47','Three good nights'),('More','','Injury, mobility, flying')],(0,sleepopen,146))
def meals(y):
    s=''
    for i,(a,b) in enumerate((('Flat white','120 cal'),('Toast, two slices','130 cal'))): s+=t(24,y+6+i*36,a,15,500)+t(366,y+6+i*36,b,15,500,.75,right=True)
    return s+pill(24,y+84,'Same as yesterday')+pill(200,y+84,'Your usual')
fuel=under('Fuel',1,'fuel',[('Today','250 cal','Two things logged'),('This week','1,890 a day','Close to target'),('What would help','25 g protein','Yoghurt covers it'),('Your targets','2,000 cal','A training day'),('Food list, beta','','8,000 foods')],(0,meals,140))
# 6 settings
def sett():
    s=L(16,56,40,40,'border-radius:50%;border:1px solid #1115;box-sizing:border-box')+chv(76,40,-135)+u(23,128,'Settings',50)
    for i,(a,c) in enumerate((('You','Male or female, height, year born, units'),('Phone and watch','Apple Health, notifications, coach'),('Look','Theme, text size, tabs shown'),('Your data','Back up, restore, bring your history'),('Account','Subscription, sign in, about'))): s+=row(232+i*84,a,'',c,h=84,col='#1113',z=22)
    return page('set',s+rule(652)+t(24,674,'How it works',14,500)+t(366,674,'Report a problem',14,500,1,right=True),lines=.05)
def goal():
    s=L(16,56,40,40,'border-radius:50%;border:1px solid #1115;box-sizing:border-box')+chv(76,40,-135)
    s+=t(25,124,'Get stronger',15,500,.75)+u(23,146,'Back squat',46)+u(23,232,'120',96)+u(156,284,'kg',30,op=.8)+t(25,340,'Your best is 107.5 kg. About 9 weeks away.',14,500,.75)
    sw=lambda y,on:L(318,y,48,28,f'border-radius:14px;background:{"#111" if on else "#1113"}')+L(340 if on else 320,y+2,24,24,'border-radius:50%;background:#fff')
    for i,(a,c,on) in enumerate((('Main goal','Your week is built round it',1),('Explosive','Starts sessions with power work',0))): s+=rule(404+i*76,'#1112')+t(24,404+i*76+18,a,18,500)+t(24,404+i*76+43,c,13,500,.66)+sw(404+i*76+24,on)
    s+=rule(556,'#1112')+t(24,576,'Change what you want',14,500)+t(366,576,'Remove',14,500,.7,right=True)
    return page('plan',s+L(24,664,342,56,'border-radius:28px;background:#111;color:#fff;font-size:13px;font-weight:500;letter-spacing:1.4px;display:flex;align-items:center;justify-content:center','SAVE'))
def skill():
    s=L(16,56,40,40,'border-radius:50%;border:1px solid #1115;box-sizing:border-box')+chv(76,40,-135)+u(23,124,'Deep squat',46)+t(25,178,'Level 3 of 5',14,500,.75)
    for i in range(5): s+=L(24+i*70,212,62,6,f'border-radius:3px;background:#111;opacity:{1 if i<2 else .55 if i==2 else .16}')
    s+=t(24,258,'Now',13,500,.66)+u(23,278,'Unassisted deep squat',31)+t(24,318,'2 × 30 to 45 s',15,500)
    s+=L(24,352,342,120,'border-radius:22px;background:#1111110d')+t(44,372,'This week',13,500,.66)+u(43,392,'1 of 3',34)+t(44,436,'Twice more and you can test for the next',13,500,.75)
    s+=rule(500,'#1112')+t(24,518,'Next',13,500,.66)+t(24,540,'Deep squat, heels down',17,500)+t(366,542,'2 × 60 s',14,500,.66,right=True)+rule(580,'#1112')+t(24,598,'All five levels',15,500)+chv(606)+rule(634,'#1112')
    return page('plan',s+L(24,664,342,56,'border-radius:28px;background:#111;color:#fff;font-size:13px;font-weight:500;letter-spacing:1.4px;display:flex;align-items:center;justify-content:center','DO IT NOW'))
k6.sheet([('1  Muscles as the body',mus),('1  A muscle tapped',mus2()),('2  One set at a time',logone())],'i1.html')
k6.sheet([('3  Charge as a sentence',why()),('4  Recover, scrolled down',recov),('5  Fuel, scrolled down',fuel)],'i2.html')
k6.sheet([('6  Settings, five rows',sett()),('7  Goal, one switch',goal()),('8  Skill, now and next',skill())],'i3.html')
