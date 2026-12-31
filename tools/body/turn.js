const {chromium}=require('playwright'),http=require('http'),fs=require('fs'),path=require('path');
const srv=http.createServer((q,r)=>{const f=path.join(__dirname,q.url.split('?')[0]);if(!fs.existsSync(f)){r.writeHead(404);return r.end()}r.writeHead(200,{'content-type':f.endsWith('.js')?'text/javascript':f.endsWith('.html')?'text/html':'application/json'});fs.createReadStream(f).pipe(r)}).listen(8917,'127.0.0.1');
(async()=>{const b=await chromium.launch({args:['--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});const p=await b.newPage({viewport:{width:1500,height:1700},deviceScaleFactor:1});p.on('pageerror',e=>console.log(e.message));await p.goto('http://127.0.0.1:8917/turn.html');await p.waitForFunction('window.ready');
const J=[['m-turn','m',Math.PI*.325,1500,1500,1.02,.56,0,Math.PI*.125],['f-turn','f',Math.PI*.325,1500,1500,1.02,.56,0,Math.PI*.125]];
for(const[n,...a]of J)for(const m of'np'){await p.evaluate(x=>go(...x),[...a.slice(0,6),m,...a.slice(6)]);await p.locator('canvas').screenshot({path:`${__dirname}/r-${n}-${m}.png`})}
await b.close();srv.close()})()
