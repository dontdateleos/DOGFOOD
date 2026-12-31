const {chromium}=require('playwright'),http=require('http'),fs=require('fs'),path=require('path');
const srv=http.createServer((q,r)=>{const f=path.join(__dirname,q.url.split('?')[0]);if(!fs.existsSync(f)){r.writeHead(404);return r.end()}r.writeHead(200,{'content-type':f.endsWith('.js')?'text/javascript':f.endsWith('.html')?'text/html':'application/octet-stream'});fs.createReadStream(f).pipe(r)}).listen(0,'127.0.0.1',async()=>{
const b=await chromium.launch({args:['--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});const p=await b.newPage({viewport:{width:1500,height:1500}});p.on('pageerror',e=>console.log(e.message));await p.goto(`http://127.0.0.1:${srv.address().port}/ren.html`);await p.waitForFunction('window.ready');
for(const[n,...a]of JSON.parse(process.argv[2])){await p.evaluate(x=>go(...x),a);await p.locator('canvas').screenshot({path:`${__dirname}/${n}.png`})}
await b.close();srv.close()})
