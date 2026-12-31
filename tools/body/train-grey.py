# Drawings of Train as a black, grey or white gradient. Run train-tone.py first, in the same folder; writes n.html there.
import os; exec(open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'train-page.py')).read().split("if __name__")[0])
import re
def page(grad,fig_mode,light,fade=None):
    """light(y) -> True where words are white."""
    tr=P('white','male'); a=tr.index('background:linear-gradient'); b=tr.index(';color:',a); s=tr[:a]+'background:'+grad+tr[b:]
    k=s.rindex('<div class="x" style="left:0;top:778px'); e=s.index('</div>',k)+6; s=s[:k]+s[e:]
    if fig_mode=='black':
        w=re.findall(r'data:image/png;base64,[^"\')]+',P('white','male')); bl=re.findall(r'data:image/png;base64,[^"\')]+',P('black','male'))
        for x,y in zip(w,bl): s=s.replace(x,y)
    s=s.replace('background:#7D17F5','background:#111')
    if fade: s=re.sub(r'<img ([^>]*?)style="',lambda m:f'<img {m.group(1)}style="-webkit-mask-image:linear-gradient(#000 0,#000 {fade[0]}%,#0000 {fade[1]}%);',s)
    def ink(m):
        y=re.search(r'top:(-?[\d.]+)px',m.group(0))
        if not y or not light(float(y.group(1))) or 'background:#c8ff00' in m.group(0): return m.group(0)
        q=m.group(0).replace('background:#111','background:#fff')
        return re.sub(r'(?<![-\w])color:#[0-9a-fA-F]+;?','',q)[:-1]+';color:#fff"'
    s=re.sub(r'<div class="x" style="[^"]*"',ink,s)
    if light(740): s=re.sub(r'(border:[^;"]*?)#111',r'\1#fff',s)
    return s
bw=page('radial-gradient(75% 26% at 62% 34%,#8d8b8c 0,#8d8b8c00 100%),linear-gradient(172deg,#050505 0,#1d1c1d 22%,#6f6d6e 46%,#cfcdcd 64%,#fafafa 86%)','black',lambda y:y<440,(44,72))
gw=page('radial-gradient(110% 32% at 80% 46%,#ffffffb0 0,#ffffff00 100%),linear-gradient(172deg,#767574 0,#a3a2a0 22%,#d0cfcd 46%,#efeeee 66%,#fdfdfc 88%)','white',lambda y:False)
wb=page('linear-gradient(176deg,#ffffff 0,#f3f2f2 26%,#c4c2c3 44%,#6b696a 58%,#1f1e1f 70%,#070707 84%)','white',lambda y:y>=470,(44,68))
bw=re.sub(r'stroke="#111"','stroke="#fff"',bw,count=1); 
sheet([('1  Black to white',bw),('2  Grey to white',gw),('3  White to black',wb)],'n.html')
