# Drawings of Train as a white, black or grey gradient. Run train-tone.py first, in the same folder; writes n3.html there.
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
gw=page('radial-gradient(110% 32% at 80% 46%,#ffffffb0 0,#ffffff00 100%),linear-gradient(172deg,#767574 0,#a3a2a0 22%,#d0cfcd 46%,#efeeee 66%,#fdfdfc 88%)','white',lambda y:False)
# White holds behind the figure and its labels; the turn to black happens in the empty space, before the row of numbers.
wb=page('linear-gradient(177deg,#fff 0,#f6f5f4 30%,#e2e0df 46%,#b3b0ae 53%,#5e5b5a 59%,#232222 64%,#0b0b0b 72%,#050505 100%)','white',lambda y:y>=500,(58,84))
_=page('linear-gradient(177deg,#fff 0,#f6f5f4 30%,#e2e0df 46%,#b3b0ae 53%,#5e5b5a 59%,#232222 64%,#0b0b0b 72%,#050505 100%)','white',lambda y:y>=500,(58,84))
_=re.findall(r'data:image/png;base64,[^"\')]+',P('white','male'))[0]
x,y,k=B['male']; X,Y,K=B['female']
g=P
P=lambda m,w:g(m,'female')
fem=page('linear-gradient(177deg,#fff 0,#f6f5f4 30%,#e2e0df 46%,#b3b0ae 53%,#5e5b5a 59%,#232222 64%,#0b0b0b 72%,#050505 100%)','white',lambda y:y>=500,(56,82))
sheet([('3  For you',wb),('3  For her',fem),('2  To compare',gw)],'n3.html')
