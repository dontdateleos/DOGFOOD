// The contact sheets of the figures' fault forms and front views. First write the drawings:
//   cd native/Engine && FIG_DUMP=/some/folder .build/debug/EnginePackageTests.xctest AppCoreTests.FigureFormsTests/testDumpForSheets
// then: node tools/figure-sheets.mjs /some/folder/figs.json /some/folder [fault front frontfault fronts all]
import fs from 'fs'; import path from 'path'; import { createRequire } from 'module';
const require = createRequire(import.meta.url); const { chromium } = require('playwright');
const [,, src, out0, ...only] = process.argv; const out = path.resolve(out0);
const rows = JSON.parse(fs.readFileSync(src, 'utf8'));
const cols = { fault: 6, front: 6, frontfault: 3, fronts: 6, all: 9 };
const sheets = {}; for (const r of rows) (sheets[r.sheet] ||= []).push(r);
const b = await chromium.launch(); const pg = await b.newPage({ deviceScaleFactor: 1 });
for (const [name, list] of Object.entries(sheets)) {
  if (only.length && !only.includes(name)) continue;
  const per = name === 'all' ? 108 : 9999;
  for (let i = 0, part = 0; i < list.length; i += per, part++) {
    const cell = name === 'all' ? 150 : 250, c = cols[name] || 6;
    const html = `<html><body style="margin:0;background:#e6e4df;font:11px Inter,Helvetica,sans-serif;color:#111">
<div style="display:grid;grid-template-columns:repeat(${c},${cell}px);gap:6px;padding:10px;width:max-content">` + list.slice(i, i + per).map(r => {
      const vb = (r.svg.match(/viewBox="([^"]+)"/) || [])[1];
      const marks = (r.marks || '').split(';').filter(Boolean).map(m => { const p = m.split(' ');
        return p[0] === 'ring' ? `<circle cx="${p[1]}" cy="${p[2]}" r="20" fill="none" stroke="#E5352B" stroke-width="1.6"/>`
          : `<path d="M${p[1]} ${p[2]}L${p[3]} ${p[4]}" stroke="#E5352B" stroke-width="1.2" stroke-dasharray="4 3" fill="none"/>`; }).join('');
      return `<div style="--pm-bg:#e6e4df"><div style="position:relative;width:${cell}px;height:${cell}px;color:#111;background:#e6e4df;outline:1px solid #cfccc5">
${r.svg.replace('<svg ', `<svg width="${cell}" height="${cell}" style="position:absolute;left:0;top:0" `)}
<svg width="${cell}" height="${cell}" viewBox="${vb}" style="position:absolute;left:0;top:0">${marks}</svg></div><div style="height:26px;overflow:hidden">${r.label}</div></div>`; }).join('') + '</div></body></html>';
    const f = path.join(out, `${name}${part ? part : ''}.html`); fs.writeFileSync(f, html);
    await pg.goto('file://' + f); const el = await pg.$('body > div');
    await el.screenshot({ path: path.join(out, `${name}${part ? part : ''}.png`) });
  }
}
await b.close();
