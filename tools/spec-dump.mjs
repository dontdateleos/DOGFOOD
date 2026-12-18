/* SPEC DUMP — the engine's own numbers, taken from the running app rather than read off the
   source. Anything computed (SIG_ALPHA is 1 - e^-1/7) comes out evaluated, which is the whole
   reason this reads the page instead of grepping the file.

   Writes three things into spec/:
     constants.json  every scalar / small-object engine parameter, evaluated
     libraries.json  the content libraries — exercises, mobility, protocols
     golden.json     inputs -> outputs for the pure scoring functions
     scenarios.json  the behavioural scenarios and their current verdicts
     golden-<area>.json  answer files for plan generation, progression, load and Charge, time
                     estimates, warm-up and cool-down, the illness check and the weekly review,
                     from the made-up histories in tools/spec-cases.js, on a frozen clock
     backup-sample.json  a made-up export file, exactly as the app's Export button writes it
                     (tools/spec-backup.js), for the Swift data layer's round-trip tests

   A native port is conformant when it reproduces golden.json exactly and passes the same
   scenarios. Regenerate with:  node tools/spec-dump.mjs
   Only the backup sample:       node tools/spec-dump.mjs --backup-only
*/
import { chromium } from 'playwright';
import { readFileSync, writeFileSync, mkdirSync } from 'fs';

const PORT = process.env.PORT || '8899';
const src = readFileSync('index.html', 'utf8');

/* Every UPPER_SNAKE const the file declares at top level. Read from the source only to get
   the NAMES; every value below is whatever the page evaluates it to. */
/* A line can declare several (const CUSUM_K = 0.5, CUSUM_H = 4), so every NAME = on a top-level
   const line counts, not only the first. A name that turns out not to be a variable is simply
   reported as not dumped. */
const names = [...new Set(src.split('\n').filter(l => l.startsWith('const '))
  .flatMap(l => [...l.matchAll(/(?:^const |,\s*)([A-Z][A-Z0-9_]{2,})\s*=(?!=)/g)].map(m => m[1])))];

/* The content libraries are large and are data rather than parameters, so they go in their
   own file — a port needs them verbatim, but nobody wants them in a diff about a threshold. */
const LIBRARY = /LIBRARY|_TESTS$|PROTOCOLS|TEMPLATES|PROGRESSION_TREES|SCENARIOS|_CUES$/;

/* RUNTIME STATE THAT HAPPENS TO BE DECLARED const. These are not engine parameters and they
   change on every load, which made the first version of this dump non-deterministic: a fresh
   id and a fresh timestamped score sample landed in constants.json each run. Excluded by name
   rather than by "looks like it changed", so a parameter that genuinely drifts still fails the
   check at the bottom instead of being quietly tolerated. */
const RUNTIME = new Set(['SCORE_LOAD_ID', 'SCORE_SAMPLES', 'EYE_ANIM_DEFAULTS',
                         'AREA_TO_MOBILITY_DOMAIN']);

/* One frozen day for everything, so nothing in spec/ depends on the day the tool is run. */
const SPEC_TODAY = '2026-06-17T07:30:00+10:00';   // a Wednesday, Brisbane time
const b = await chromium.launch({ executablePath: process.env.CHROME || '/opt/pw-browsers/chromium' });
/* THE SAMPLE EXPORT. A fresh page on the frozen clock, a made-up history covering every key
   family, then the app's own Export button; done twice and the two files must be identical. */
const backupSrc = readFileSync('tools/spec-backup.js', 'utf8');
async function runBackup(){
  const ctx = await b.newContext({ viewport:{ width:390, height:844 }, timezoneId:'Australia/Brisbane' });
  const pg = await ctx.newPage();
  const berrs = []; pg.on('pageerror', e => berrs.push(String(e)));
  await pg.clock.setFixedTime(new Date(SPEC_TODAY));
  await pg.goto(`http://127.0.0.1:${PORT}/index.html`);
  await pg.waitForTimeout(3500);
  const text = await pg.evaluate(backupSrc);
  await ctx.close();
  if(berrs.length) console.log('backup page errors:', berrs.slice(0,3));
  return text;
}
async function writeBackup(){
  const one = await runBackup(), two = await runBackup();
  if(one !== two){ console.error('NOT DETERMINISTIC — the sample export differed between two runs'); process.exit(1); }
  mkdirSync('spec', { recursive:true });
  writeFileSync('spec/backup-sample.json', one);
  console.log('backup    :', Object.keys(JSON.parse(one)).length, 'keys in backup-sample.json');
}
if(process.argv.includes('--backup-only')){ await writeBackup(); await b.close(); process.exit(0); }
const p = await (await b.newContext({ viewport:{ width:390, height:844 }, timezoneId:'Australia/Brisbane' })).newPage();
const errs = []; p.on('pageerror', e => errs.push(String(e)));
await p.clock.setFixedTime(new Date(SPEC_TODAY));
await p.goto(`http://127.0.0.1:${PORT}/index.html`);
await p.waitForTimeout(3500);

const dump = async page => page.evaluate(ns => {
  const out = {}, missing = [];
  for(const n of ns){
    try {
      const v = eval(n);
      if(typeof v === 'function'){ missing.push(n + ' (function)'); continue; }
      /* A pattern is written as its source and flags, not as the {} JSON would make of it. */
      out[n] = JSON.parse(JSON.stringify(v, (k, val) =>
        typeof val === 'function' ? '[fn]' : val === Infinity ? '[Infinity]'
        : val instanceof RegExp ? { regex: val.source, flags: val.flags } : val));
    } catch(e){ missing.push(n + ' (' + e.message.slice(0, 40) + ')'); }
  }
  return { out, missing };
}, names.filter(n => !RUNTIME.has(n)));

/* GOLDEN CASES for the pure scorer. scoresForEntry takes an entry and a trailing summary and
   returns two numbers; it touches no storage and no DOM, so it is the one part of the cascade
   that can be pinned exactly. The cases walk each input to its edges and past them. */
const dumped = await dump(p);

/* THE TOOL CHECKS ITSELF. A spec nobody can regenerate byte-for-byte is a spec that drifts
   from the code it claims to describe, and the only way to know is to do it twice. */
const second = await dump(p);
const drifted = Object.keys(dumped.out).filter(k =>
  JSON.stringify(dumped.out[k]) !== JSON.stringify(second.out[k]));

const golden = await p.evaluate(() => {
  const T = (n, d, w, h) => ({ durationN:n, avgDuration:d, wakeTimeN:n, avgWakeTime:w, hrvN:n, avgHRV:h });
  const cases = [
    ['empty',              {}, null],
    ['duration only',      { durationHrs:8 }, null],
    ['short sleep',        { durationHrs:5 }, null],
    ['over 8h',            { durationHrs:9.5 }, null],
    ['wake 0',             { wakeTimeOura:0 }, null],
    ['wake 30',            { wakeTimeOura:30 }, null],
    ['wake 90 (clamps)',   { wakeTimeOura:90 }, null],
    ['hrv at baseline',    { hrvOura:60, hrvBaseline:60 }, null],
    ['hrv under',          { hrvOura:40, hrvBaseline:60 }, null],
    ['hrv over (clamps)',  { hrvOura:120, hrvBaseline:60 }, null],
    ['garmin wins hrv',    { hrvOura:40, hrvGarmin:70, hrvBaseline:60 }, null],
    ['oura wins wake',     { wakeTimeOura:10, wakeTimeGarmin:60 }, null],
    ['all three',          { durationHrs:7.5, wakeTimeOura:20, hrvOura:55, hrvBaseline:60 }, null],
    ['trailing under min', { durationHrs:7.5, wakeTimeOura:20, hrvOura:55, hrvBaseline:60 }, T(2, 8, 15, 60)],
    ['trailing at min',    { durationHrs:7.5, wakeTimeOura:20, hrvOura:55, hrvBaseline:60 }, T(3, 8, 15, 60)],
    ['trailing rich',      { durationHrs:7.5, wakeTimeOura:20, hrvOura:55, hrvBaseline:60 }, T(30, 7, 25, 50)],
    ['hrv no baseline',    { hrvOura:55 }, null],
    ['zero duration',      { durationHrs:0 }, null],
  ];
  const rows = cases.map(([name, entry, trailing]) => ({
    name, entry, trailing, out: scoresForEntry(entry, trailing)
  }));
  /* TWO PURE HELPERS USED TO BE PINNED HERE AND BOTH ARE GONE FROM THE APP.
     scoreLadderLabel existed only to relabel a figure the morning rating had been blended
     into, and went with the rating in .508. bandOf split a score into low/mid/high and had
     one caller, the placebo-effect readout, so it went with blind days in .606. Nothing
     replaced either, so there is nothing for a port to reproduce — pinning a function the
     app no longer has is how this tool stopped running at all, which is worse than a spec
     that is merely thin. */
  return { scoresForEntry: rows };
});

const scenarios = await p.evaluate(async () => {
  const rows = await runEngineScenarioSuite();
  return rows.map(r => ({ id:r.id, backlogRef:r.backlogRef, description:r.description,
                          pass:r.pass, note:r.note || null }));
});

console.log('page errors:', errs.length ? errs.slice(0,3) : 'none');

/* THE ANSWER FILES. Everything these cases touch reads "today", so each run gets a fresh page
   whose clock is frozen at SPEC_TODAY in Brisbane time and whose storage starts empty. The
   cases are run on two separate pages and must agree, the same self-check as above. */
const casesSrc = readFileSync('tools/spec-cases.js', 'utf8');
async function runCases(){
  const ctx = await b.newContext({ viewport:{ width:390, height:844 }, timezoneId:'Australia/Brisbane' });
  const pg = await ctx.newPage();
  const cerrs = []; pg.on('pageerror', e => cerrs.push(String(e)));
  await pg.clock.setFixedTime(new Date(SPEC_TODAY));
  await pg.goto(`http://127.0.0.1:${PORT}/index.html`);
  await pg.waitForTimeout(3500);
  /* The made-up sample, for the cases that start from it (two sessions on one day). */
  await pg.evaluate(t => { window.__specSample = t; }, readFileSync('spec/backup-sample.json', 'utf8'));
  const res = await pg.evaluate(casesSrc);
  await ctx.close();
  if(cerrs.length) console.log('case page errors:', cerrs.slice(0,3));
  return res;
}
const areas = await runCases();
const areas2 = await runCases();
const caseDrift = Object.keys(areas).filter(k => JSON.stringify(areas[k]) !== JSON.stringify(areas2[k]));

/* THE STUDIO TOKENS. Each theme on its own page, seeded with a made-up lifter and reloaded so
   the screens are full, then every tab asked what it computes (tools/spec-tokens.js). */
const tokSrc = readFileSync('tools/spec-tokens.js', 'utf8');
const TABS = { insights:'Workouts', fuel:'Fuel', recover:'Recover', plan:'Build', injuries:'Skills', data:'Trends', settings:'Settings' };
async function surveyTheme(mode){
  const ctx = await b.newContext({ viewport:{ width:390, height:844 }, timezoneId:'Australia/Brisbane' });
  await ctx.addInitScript(m => { try{ localStorage.setItem('studio:mode', m); }catch(e){} }, mode);
  const pg = await ctx.newPage();
  await pg.clock.setFixedTime(new Date(SPEC_TODAY));
  await pg.goto(`http://127.0.0.1:${PORT}/index.html`); await pg.waitForTimeout(3500);
  await pg.evaluate(`(${tokSrc}).seed()`); await pg.reload(); await pg.waitForTimeout(3500);
  const byTab = {};
  for(const t of Object.keys(TABS)){
    await pg.evaluate(t => document.querySelector(`.tab[data-tab="${t}"]`).click(), t);
    await pg.waitForTimeout(900);
    byTab[t] = await pg.evaluate(`(${tokSrc}).survey(${JSON.stringify(t)})`);
  }
  await ctx.close();
  return byTab;
}
/* Merge a list across tabs: sum the counts, keep the first example, most used first. */
const mergeTop = (lists, key, n) => {
  const m = new Map();
  for(const l of lists) for(const x of l){ const e = m.get(x[key]) || { [key]:x[key], count:0, example:x.example }; e.count += x.count; m.set(x[key], e); }
  return [...m.values()].sort((a, c) => c.count - a.count || (a[key] < c[key] ? -1 : 1)).slice(0, n);
};
const tokens = { themes:{}, tabs:{} };
for(const mode of ['white', 'black']){
  const byTab = await surveyTheme(mode);
  const all = Object.values(byTab);
  const { ['--tb']:_, ...vars } = byTab.insights.vars;
  const pills = new Map(); all.forEach(x => x.pills.forEach(pl => { const k = JSON.stringify({ ...pl, example:undefined }); if(!pills.has(k)) pills.set(k, pl); }));
  tokens.themes[mode] = {
    name: mode === 'white' ? 'White' : 'Studio Black',
    vars, body: byTab.insights.body,
    type: mergeTop(all.map(x => x.type), 'style', 40),
    textColours: mergeTop(all.map(x => x.textColours), 'colour', 16),
    fills: mergeTop(all.map(x => x.fills), 'colour', 16),
    radii: mergeTop(all.map(x => x.radii), 'radius', 15),
    padding: mergeTop(all.map(x => x.padding), 'value', 20),
    gaps: mergeTop(all.map(x => x.gaps), 'value', 12),
    pills: [...pills.values()],
  };
  for(const [t, x] of Object.entries(byTab)){
    tokens.tabs[t] = tokens.tabs[t] || { label: TABS[t] };
    tokens.tabs[t].band = x.vars['--tb'];
    tokens.tabs[t]['gutter_' + mode] = x.gutter;
  }
}
await writeBackup();
await b.close();

mkdirSync('spec', { recursive:true });
const consts = {}, libs = {};
for(const [k, v] of Object.entries(dumped.out)) (LIBRARY.test(k) ? libs : consts)[k] = v;

const stamp = { generatedFrom: (src.match(/const APP_VERSION = '([^']+)'/) || [])[1],
                generatedBy: 'tools/spec-dump.mjs' };
writeFileSync('spec/constants.json', JSON.stringify({ ...stamp, constants:consts }, null, 1));
writeFileSync('spec/libraries.json', JSON.stringify({ ...stamp, libraries:libs }, null, 1));
writeFileSync('spec/golden.json',    JSON.stringify({ ...stamp, ...golden }, null, 1));
writeFileSync('spec/scenarios.json', JSON.stringify({ ...stamp, scenarios }, null, 1));
writeFileSync('spec/tokens.json', JSON.stringify({ ...stamp, frozenAt: SPEC_TODAY,
  note: 'Computed styles from the running app at 390x844. type is "size | weight | line-height | letter-spacing | transform | family", most used first. gutter is the left edge of the first wide block on each tab.',
  ...tokens }, null, 1));
for(const [area, body] of Object.entries(areas))
  writeFileSync(`spec/golden-${area}.json`, JSON.stringify({ ...stamp, frozenAt: SPEC_TODAY, ...body }, null, 1));

console.log('constants :', Object.keys(consts).length);
console.log('libraries :', Object.keys(libs).length);
console.log('golden    :', golden.scoresForEntry.length, 'scorer cases');
console.log('scenarios :', scenarios.filter(s=>s.pass).length + '/' + scenarios.length, 'pass');
if(dumped.missing.length) console.log('not dumped:', dumped.missing.length,
  '(' + dumped.missing.slice(0,4).join(', ') + (dumped.missing.length>4 ? ', …' : '') + ')');
for(const [area, body] of Object.entries(areas))
  console.log(('golden-' + area).padEnd(10), ':', (body.cases || []).length, 'cases');
if(caseDrift.length){
  console.error('NOT DETERMINISTIC — these answer files differed between two runs:', caseDrift.join(', '));
  process.exit(1);
}
if(drifted.length){
  console.error('NOT DETERMINISTIC — these changed between two dumps of the same page:');
  drifted.forEach(k => console.error('   ' + k));
  console.error('Either they are runtime state (add to RUNTIME) or the engine is not stable.');
  process.exit(1);
}
console.log('determinism: two dumps identical across', Object.keys(dumped.out).length, 'values');
