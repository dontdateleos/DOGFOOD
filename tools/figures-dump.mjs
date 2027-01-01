/* FIGURES DUMP — the exercise figures (PACEMADE FIGURES in index.html), taken from the running app
   for the Swift port (docs/swift/PLAN.md, step 4).

   The web draws each figure from data: a table of poses (ARC: a start pose, an end pose, sometimes
   a middle one, the implement and the muscles it works), a map from library ids to those poses
   (MAP, EQ_OVER), the name rules that pick a figure for a drill's words (NAME_FIX, RULES), and a
   renderer that turns a pose into an SVG. This writes the data, read off the page rather than the
   source, into spec/figures.json, with answers the Swift renderer must reproduce:

     arc, map, eqOver, nameFix, rules   the tables, verbatim (regular expressions as their source)
     lib       the library fields the figures read: name, aliases, area, secondaryArea (in order)
     ids       PM.ids(): every id that has a figure, in the app's order
     names     PM.idFor(name) for every library name and alias, every warm-up and mobility
               library line, and every drill and lift name the sample day asks for
     svg       per id, an FNV-1a 64 hash of PM.svg(id, k, ...) for k = 0, 0.5, 1, small and
               "lite" (as the drills animate) and large and full (the log sheet and How-to)
     viewBox   per id, the box the figure is fitted to

   Needs the app built and served (node tools/build-web.mjs; cd www && python3 -m http.server 8899).
   Run:  node tools/figures-dump.mjs
         node tools/figures-dump.mjs --full DIR    also writes every hashed SVG into DIR (to diff) */
import { chromium } from 'playwright';
import { readFileSync, writeFileSync, mkdirSync } from 'fs';

const PORT = process.env.PORT || '8899';
const SPEC_TODAY = '2026-06-17T07:30:00+10:00';   // as spec-dump.mjs
const fullAt = process.argv.indexOf('--full'), FULL = fullAt > 0 ? process.argv[fullAt + 1] : null;
const version = (readFileSync('index.html', 'utf8').match(/APP_VERSION\s*=\s*'([^']+)'/) || [])[1] || '?';

const b = await chromium.launch({ executablePath: process.env.CHROME || '/opt/pw-browsers/chromium' });
async function page() {
  const ctx = await b.newContext({ viewport: { width: 390, height: 844 }, timezoneId: 'Australia/Brisbane' });
  await ctx.route(u => !/^http:\/\/127\.0\.0\.1[:/]/.test(String(u)), r => r.abort());
  const pg = await ctx.newPage();
  const errs = []; pg.on('pageerror', e => errs.push(String(e)));
  await pg.clock.setFixedTime(new Date(SPEC_TODAY));
  await pg.goto(`http://127.0.0.1:${PORT}/index.html`);
  await pg.waitForTimeout(3500);
  return { ctx, pg, errs };
}

/* 1. The names the sample day asks a figure for: the made-up sample loaded as screens-web.mjs
   loads it, then every drill list the warm-up and cool-down draw and every name PM.idFor is
   asked for while the log sheet is open on each stage. */
const sample = readFileSync('spec/backup-sample.json', 'utf8');
const asked = new Set();
{
  const { ctx, pg } = await page();
  await pg.evaluate(async text => {
    const res = await window.storage.list('');
    for (const k of (res && res.keys) || []) await window.storage.delete(k);
    const data = JSON.parse(text);
    for (const k of Object.keys(data)) await window.storage.set(k, storageValueFor(data[k]));
  }, sample);
  await pg.reload();
  await pg.waitForTimeout(3500);
  const got = await pg.evaluate(async () => {
    const seen = [];
    const idFor = PM.idFor; PM.idFor = n => { seen.push(String(n)); return idFor(n); };
    const rdl = window.renderDrillList;
    window.renderDrillList = function (host, key, items) { (items || []).forEach(it => { if (!it.note && !it.prose && it.html) seen.push(it.html); }); return rdl.apply(this, arguments); };
    try { await generateWarmup(); } catch (e) {}
    try { await generateMobility(); } catch (e) {}
    try { document.querySelector('.tab[data-tab="insights"]').click(); openLogFromAnywhere(); } catch (e) {}
    await new Promise(r => setTimeout(r, 1500));
    for (const t of ['Lifts', 'Cooldown', 'Warm-up']) {
      const bt = [...document.querySelectorAll('#logSheet button')].find(x => x.textContent.trim() === t);
      if (bt) { bt.click(); await new Promise(r => setTimeout(r, 900)); }
    }
    return seen;
  });
  got.forEach(n => asked.add(n));
  await ctx.close();
}

/* 2. The tables and the answers, on a fresh page (nothing stored). */
const { ctx, pg, errs } = await page();
const flow = readFileSync('tools/flow/moves.txt', 'utf8').split('\n').filter(l => l.includes('|') && !l.startsWith('#')).map(l => l.split('|')[1].trim()).filter(Boolean)
  .concat(JSON.parse(readFileSync('native/App/Resources/exercises.json', 'utf8')).exercises.map(e => e.name));   // the searchable extras too
const out = await pg.evaluate(({ asked, full, flow }) => {
  const strip = o => JSON.parse(JSON.stringify(o, (k, v) => k === 'fit' ? undefined : v));
  const arc = strip(PM.ARC);           // fitOf() caches each figure's box on its entry: not data
  const L = EXERCISE_LIBRARY, lib = {};
  for (const id in L) lib[id] = { name: L[id].name, aliases: L[id].aliases || [], area: L[id].area ?? null, secondaryArea: L[id].secondaryArea ?? null };
  /* Every line a drill can be made from. */
  const lines = new Set();
  for (const id in L) { lines.add(L[id].name); (L[id].aliases || []).forEach(a => lines.add(a)); }
  const walk = v => { if (typeof v === 'string') lines.add(v); else if (Array.isArray(v)) v.forEach(walk); else if (v && typeof v === 'object') Object.values(v).forEach(walk); };
  walk(WARMUP_LIBRARY); walk(MOBILITY_LIBRARY);
  asked.forEach(n => lines.add(n));
  flow.forEach(n => lines.add(n));       // the flow library's names (tools/flow/moves.txt)
  // Each sport's routines for before and after a game or practice.
  for (const k in SPORTS) for (const part of ['beforeSession', 'afterSession']) (SPORTS[k][part] || []).forEach(m => lines.add(m.name));
  const names = {};
  [...lines].sort().forEach(n => { names[n] = PM.idFor(n); });
  /* FNV-1a, 64 bits, over the UTF-8 bytes. */
  const enc = new TextEncoder();
  const fnv = s => { let h = 0xcbf29ce484222325n; for (const c of enc.encode(s)) { h ^= BigInt(c); h = (h * 0x100000001b3n) & 0xffffffffffffffffn; } return h.toString(16).padStart(16, '0'); };
  const ids = PM.ids(), svg = {}, viewBox = {}, texts = {};
  const KS = [0, 0.5, 1];
  for (const id of ids) {
    const row = [];
    for (const k of KS) { const s = PM.svg(id, k, { sm: true, lite: true, uid: 'x' }); row.push(fnv(s)); if (full) texts[`${id}-sm-${k}`] = s; }
    for (const k of KS) { const s = PM.svg(id, k, { uid: 'x' }); row.push(fnv(s)); if (full) texts[`${id}-hero-${k}`] = s; }
    svg[id] = row;
    viewBox[id] = (PM.svg(id, 1, { uid: 'x' }).match(/viewBox="([^"]+)"/) || [])[1];
  }
  const rx = list => list.map(([re, t]) => [re.source, t]);
  return { arc, map: PM.MAP, eqOver: null, nameFix: rx(PM.NAME_FIX), lib, ids, names, svg, viewBox, ks: KS, texts };
}, { asked: [...asked], full: !!FULL, flow });

/* EQ_OVER and RULES are not on window.PM: read from the source text of the figures' script and
   evaluated in the page, so the values are the app's own. */
const figSrc = await pg.evaluate(() => [...document.scripts].map(s => s.textContent).find(t => t.includes('var EQ_OVER=')) || '');
const grab = name => { const i = figSrc.indexOf(`var ${name}=`); if (i < 0) throw new Error(`no ${name}`); let d = 0, j = figSrc.indexOf('=', i) + 1;
  for (let p = j; p < figSrc.length; p++) { const c = figSrc[p]; if (c === '[' || c === '{') d++; else if (c === ']' || c === '}') { d--; if (d === 0) return figSrc.slice(j, p + 1); } } throw new Error(`unterminated ${name}`); };
out.eqOver = await pg.evaluate(src => JSON.parse(JSON.stringify((0, eval)('(' + src + ')'), (k, v) => v === undefined ? null : v)), grab('EQ_OVER'));
out.rules = await pg.evaluate(src => (0, eval)('(' + src + ')').map(([re, t]) => [re.source, t]), grab('RULES'));
await ctx.close();
await b.close();
if (errs.length) console.log('page errors:', errs.slice(0, 3));

const texts = out.texts; delete out.texts;
const doc = { generatedFrom: version, generatedBy: 'tools/figures-dump.mjs',
  description: 'The exercise figures: pose tables, name rules, and hashes of the SVG each figure draws (see the tool)', ...out };
writeFileSync('spec/figures.json', JSON.stringify(doc, null, 1) + '\n');
console.log(`spec/figures.json: ${out.ids.length} figures, ${Object.keys(out.arc).length} poses, ${Object.keys(out.names).length} names (${asked.size} from the sample day)`);
if (FULL) { mkdirSync(FULL, { recursive: true }); for (const [k, s] of Object.entries(texts)) writeFileSync(`${FULL}/${k}.svg`, s); console.log(`${Object.keys(texts).length} SVGs in ${FULL}`); }
