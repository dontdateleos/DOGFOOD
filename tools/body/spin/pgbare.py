import k6,base64,io,re
from PIL import Image
b=io.BytesIO(); Image.new('RGBA',(2,2)).save(b,'png'); blank='data:image/png;base64,'+base64.b64encode(b.getvalue()).decode()
k6.CO={'male':blank,'female':blank}; k6.dot=lambda *a:''
k6.sheet([('x',k6.b1())],'bare.html')
