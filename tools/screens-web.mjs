/* SCREENS (WEB) — reference screenshots of the current app, for matching the Swift screens
   against (docs/swift/PLAN.md, step 3: "each screen matched against the current app's screenshot").

   Builds www/ (node tools/build-web.mjs), serves it (uses a server already on PORT if it serves
   the same index.html, otherwise starts its own on a free port and stops it after), freezes the
   clock at 2026-06-17 07:30 Brisbane like tools/spec-dump.mjs, loads the made-up
   spec/backup-sample.json into storage the way the app's Bulk Import does (storage.set of
   storageValueFor(value) per key, then a reload), and screenshots each screen at 390x844, scale 2,
   in White and Studio Black (onboarding is shot with nothing stored, the first run):

     docs/swift/screens/web/<screen>-<theme>.png      theme: white | black

   Two settings in the sample are overridden after the import: studio:mode (the theme being shot)
   and appearance:textScale (the sample says 1.1; own text size is cut from the Swift app, CUTS.md
   #17, so both sides are shot at the default size).

   Deterministic: run it twice and the PNGs are identical (it checks one screen twice itself).
   Needs the Inter font installed (fc-list | grep Inter) and Playwright's Chromium.
   Run:  node tools/screens-web.mjs            all screens
         node tools/screens-web.mjs train log  only these */
import { chromium } from 'playwright';
import { readFileSync, writeFileSync, mkdirSync } from 'fs';
import { execSync, spawn } from 'child_process';
import { createHash } from 'crypto';
import net from 'net';

const SPEC_TODAY = '2026-06-17T07:30:00+10:00';   // a Wednesday, Brisbane time (as spec-dump.mjs)
const OUT = 'docs/swift/screens/web';
const THEMES = ['white', 'black'];

/* Each screen: how to get there from a fresh load. The Train screen is the Workouts tab
   (data-tab="insights"), which holds today's session; the log sheet is what its Resume / Start
   button opens (openLogFromAnywhere), on its first stage (Warm-up), loglifts is the same sheet
   on Lifts, and rest is the countdown after the first set is logged. The tab bar reads Train, Fuel, Recover, Build, Track; Track is data-tab="data".
   Settings is the gear. Only the first 844 points of each screen are shot. */
const tab = t => async pg => { await pg.evaluate(t => document.querySelector(`.tab[data-tab="${t}"]`).click(), t); await pg.waitForTimeout(900); };
const SCREENS = {
  train:    tab('insights'),
  log:      async pg => { await tab('insights')(pg); await pg.evaluate(() => openLogFromAnywhere()); await pg.waitForTimeout(1200); },
  loglifts: async pg => { await SCREENS.log(pg); await pg.evaluate(() => [...document.querySelectorAll('#logSheet button')].find(b => b.textContent.trim() === 'Lifts').click()); await pg.waitForTimeout(1000); },
  /* loghero: Lifts, scrolled so the figure of the lift being logged sits mid-screen, held still
     at the end of its move (k = 1) so the shot is the same each time. */
  loghero:  async pg => { await SCREENS.loglifts(pg); await pg.evaluate(() => document.querySelector('#logSheet .s2-cur .lf-hero').scrollIntoView({ block: 'center' })); await pg.waitForTimeout(400);
    await pg.evaluate(() => document.querySelectorAll('#logSheet .s2-cur .lf-hero .pmfig').forEach(e => { e.dataset.anim = '0'; e.__pmLast = null; e.innerHTML = PM.svg(e.dataset.pm, 1, { sm: false, lite: false, uid: 'h' }); })); await pg.waitForTimeout(400); },
  /* The rest timer: Log set on the first set of the first lift starts the rest the set calls for,
     and the full-screen countdown comes up over the sheet. The clock stands still, so it shows the
     whole rest. */
  rest:     async pg => { await SCREENS.loglifts(pg); await pg.evaluate(() => document.querySelector('#logSheet .s2-logset').click()); await pg.waitForTimeout(1200); },
  fuel:     tab('fuel'),
  recover:  tab('recover'),
  build:    tab('plan'),
  track:    tab('data'),
  settings: async pg => { await pg.evaluate(() => document.querySelector('.s2-gear').click()); await pg.waitForTimeout(900); },
  /* Pages behind rows: Backup & data (the fourth Settings row), Plan the week (Build's Program
     row) and Block (Build's first row). */
  backup:   async pg => { await SCREENS.settings(pg); await pg.evaluate(() => document.querySelectorAll('#panel-settings .s2-menu .row')[3].click()); await pg.waitForTimeout(1200); },
  program:  async pg => { await tab('plan')(pg); await pg.evaluate(() => document.querySelectorAll('#panel-plan .s2-menu .row')[1].click()); await pg.waitForTimeout(1200); },
  block:    async pg => { await tab('plan')(pg); await pg.evaluate(() => document.querySelectorAll('#panel-plan .s2-menu .row')[0].click()); await pg.waitForTimeout(1200); },
  /* Build › Weight (the fifth row): planWeightSheet. */
  weight:   async pg => { await tab('plan')(pg); await pg.evaluate(() => document.querySelectorAll('#panel-plan .s2-menu .row')[4].click()); await pg.waitForTimeout(1500); },
  /* Block with its first week chip opened (openBlockWeek). */
  blockweek: async pg => { await SCREENS.block(pg); await pg.evaluate(() => document.querySelector('#panel-plan .wk[data-start]').click()); await pg.waitForTimeout(1200); },
  /* The first run: nothing in storage (see EMPTY), on Train. */
  onboarding: tab('insights'),
  /* What the big buttons open: Fuel's Log meal and (on Hydration) Add water, Recover's See why
     (the charge sheet) and the morning check-in (Check in when there is no charge yet). */
  meal:     async pg => { await tab('fuel')(pg); await pg.evaluate(() => document.querySelector('#panel-fuel .s3-hero .go').click()); await pg.waitForTimeout(1200); },
  water:    async pg => { await tab('fuel')(pg); await clickText(pg, '#panel-fuel button', 'Hydration'); await pg.evaluate(() => document.querySelector('#panel-fuel .s3-hero .go').click()); await pg.waitForTimeout(1200); },
  why:      async pg => { await tab('recover')(pg); await pg.evaluate(() => document.querySelector('#panel-recover .s3-hero .go').click()); await pg.waitForTimeout(1500); },
  checkin:  async pg => { await tab('recover')(pg); await pg.evaluate(() => maybeAskMorning(true)); await pg.waitForTimeout(1200); },
  mind:     async pg => { await tab('recover')(pg); await clickText(pg, '#panel-recover button', 'Mind'); await pg.evaluate(() => document.querySelector('#panel-recover .s3-hero .go').click()); await pg.waitForTimeout(1200); },
  /* Train's Week, Track's History and Muscles. */
  trainweek: async pg => { await tab('insights')(pg); await clickText(pg, 'button', 'Week'); },
  history:  async pg => { await tab('data')(pg); await pg.evaluate(() => activateDataSubView('history')); await pg.waitForTimeout(1000); },
  muscles:  async pg => { await tab('data')(pg); await pg.evaluate(() => activateDataSubView('muscles')); await pg.waitForTimeout(1200); },
  /* Build's Body guide; Settings' Body metrics, Apple Health and Account & backup. */
  bodyguide: async pg => { await tab('plan')(pg); await pg.evaluate(() => window.__s3guide.open()); await pg.waitForTimeout(1200); },
  bodymetrics: async pg => { await SCREENS.devices(pg); await clickText(pg, '#panel-settings .group-head', 'Body metrics'); },
  health:   async pg => { await SCREENS.devices(pg); await clickText(pg, '#panel-settings .group-head', 'Connect devices'); },
  account:  async pg => { await SCREENS.backup(pg); await clickText(pg, '#panel-settings .group-head', 'Account & backup'); },
  /* Settings › Display › Appearance, as the iPhone app shows it (the native-only Haptics row). */
  appearance: async pg => { await pg.evaluate(() => document.documentElement.classList.add('native-app')); await SCREENS.settings(pg); await pg.evaluate(() => document.querySelectorAll('#panel-settings .s2-menu .row')[1].click()); await pg.waitForTimeout(1200); await clickText(pg, '#panel-settings .group-head', 'Appearance'); },
  /* Build › Goals with the main goal open in its editor (Type, power, how much it matters, Remove). */
  strength: async pg => { await tab('plan')(pg); await pg.evaluate(() => document.querySelectorAll('#panel-plan .s2-menu .row')[3].click()); await pg.waitForTimeout(1200); await pg.evaluate(() => document.querySelector('.row.big.lime').click()); await pg.waitForTimeout(1500); },
  mobility: async pg => { await tab('plan')(pg); await pg.evaluate(() => document.querySelectorAll('#panel-plan .s2-menu .row')[3].click()); await pg.waitForTimeout(1200); await pg.evaluate(() => document.querySelector('.row.big.pink').click()); await pg.waitForTimeout(1500); },
  assessment: async pg => { await SCREENS.mobility(pg); await pg.evaluate(() => document.getElementById('mobilityAssessmentStartBtn').click()); await pg.waitForTimeout(1500); },
  skillsheet: async pg => { await SCREENS.mobility(pg); await pg.evaluate(() => document.querySelector('.skill-lane[data-skill-key="deepsquat"]').click()); await pg.waitForTimeout(1500); },
  sharecard: async pg => { await SCREENS.review(pg); await pg.evaluate(async () => { navigator.canShare = () => true; navigator.share = async ({ files }) => { const im = document.createElement('img'); im.src = URL.createObjectURL(files[0]); im.style.cssText = 'position:fixed;left:0;top:0;width:390px;z-index:2147483647;outline:100vmax solid #000;background:#000'; document.body.appendChild(im); await new Promise(r => im.onload = r); }; [...document.querySelectorAll('.shr')].filter(e => e.getBoundingClientRect().width > 0)[0].click(); }); await pg.waitForTimeout(2500); },
  runstart: async pg => { await tab('plan')(pg); await pg.evaluate(() => document.querySelectorAll('#panel-plan .s2-menu .row')[2].click()); await pg.waitForTimeout(1200); await pg.evaluate(() => document.querySelectorAll('#goalListRows .goal-lane')[1].click()); await pg.waitForTimeout(800); await pg.evaluate(() => document.getElementById('saveRunStartBtn').scrollIntoView({ block: 'end' })); await pg.waitForTimeout(400); },
  goaledit: async pg => { await tab('plan')(pg); await pg.evaluate(() => document.querySelectorAll('#panel-plan .s2-menu .row')[2].click()); await pg.waitForTimeout(1200); await pg.evaluate(() => document.querySelector('#goalListRows .goal-lane').click()); await pg.waitForTimeout(800); },
  /* Week in review (the Week tab's count opens it), its figures counted up. */
  review:   async pg => { await SCREENS.trainweek(pg); await pg.evaluate(() => document.querySelector('.s2-wkstats').click()); await pg.waitForTimeout(2500); },
  /* Track › History › See all: every workout by month. */
  allworkouts: async pg => { await SCREENS.history(pg); await pg.evaluate(() => window.__s2allWorkouts()); await pg.waitForTimeout(1200); },
  /* Track's pages: Charge's (a Trends row), the 15 Jun workout and its edit form, Back Squat's page, Lifts and Blocks. */
  metric:   async pg => { await tab('data')(pg); await pg.evaluate(() => document.querySelector('#trendMetricPills .type-btn[data-metric="charge"]').click()); await pg.waitForTimeout(2500); },
  workout:  async pg => { await SCREENS.history(pg); await pg.evaluate(() => window.__s2workout('2026-06-15', null)); await pg.waitForTimeout(1200); },
  workoutedit: async pg => { await SCREENS.workout(pg); await pg.evaluate(() => document.querySelector('#s2page .pg-edit').click()); await pg.waitForTimeout(1000); },
  lift:     async pg => { await SCREENS.history(pg); await pg.evaluate(() => window.__s2lift('back squat', 'Back Squat')); await pg.waitForTimeout(1500); },
  lifts:    async pg => { await SCREENS.history(pg); await pg.evaluate(() => window.__s2lifts()); await pg.waitForTimeout(1200); },
  blocks:   async pg => { await SCREENS.history(pg); await pg.evaluate(() => window.__s2blocks()); await pg.waitForTimeout(1500); },
  devices:  async pg => { await SCREENS.settings(pg); await pg.evaluate(() => document.querySelectorAll('#panel-settings .s2-menu .row')[0].click()); await pg.waitForTimeout(1200); },
  /* Settings › About's score readouts, and Program's More opened, scrolled to the end of the sheet. */
  about:    async pg => { await SCREENS.settings(pg); await pg.evaluate(() => document.querySelectorAll('#panel-settings .s2-menu .row')[4].click()); await pg.waitForTimeout(1200); },
  /* The celebration rain (celebrate(), CELEBRATE) on Train, held still part way down: the fixed
     clock seeds it, so it is the same rain every run and the same one the Swift app draws for
     -PMScreen confetti. 600 ms in (confetti) and 1,300 ms in (confettilate). */
  confetti: async pg => { await tab('insights')(pg); await holdRain(pg, 600); },
  confettilate: async pg => { await tab('insights')(pg); await holdRain(pg, 1300); },
  /* Session done: every set of the session ticked by the log sheet's Finish workout (on the
     Cooldown stage it saves the whole session), the page up and its motion over, the banner's
     endless candy held 2 s into its fall (as the Swift app holds it for -PMScreen done). */
  done:     async pg => { await SCREENS.log(pg); await pg.evaluate(() => [...document.querySelectorAll('#logSheet button')].find(b => b.textContent.trim() === 'Cooldown').click()); await pg.waitForTimeout(900);
    await pg.evaluate(() => document.querySelector('#logSheet .s2-logset').click()); await pg.waitForTimeout(4000);
    await pg.evaluate(() => document.querySelectorAll('#s2done .bn .cf').forEach(e => e.getAnimations().forEach(a => { a.pause(); a.currentTime = 2000; }))); await pg.waitForTimeout(300); },
  /* How to: Train's first lift row (Back Squat), its figure held at the end of its move (k = 1). */
  howto:    async pg => { await tab('insights')(pg); await pg.evaluate(() => document.querySelector('#panel-insights li[data-howto]').click()); await pg.waitForTimeout(1200);
    await pg.evaluate(() => document.querySelectorAll('.lf-sheet .pmfig').forEach(e => { e.dataset.anim = '0'; e.__pmLast = null; e.innerHTML = PM.svg(e.dataset.pm, 1, { sm: false, lite: false, uid: 'h' }); })); await pg.waitForTimeout(400); },
  /* Settings › About › Legal, and with its Privacy policy fold open. */
  legal:    async pg => { await SCREENS.about(pg); await clickText(pg, '#panel-settings .group-head', 'Legal'); },
  privacy:  async pg => { await SCREENS.legal(pg); await clickText(pg, '#panel-settings summary', 'Privacy policy'); },
  scorelog: async pg => { await SCREENS.about(pg); await clickText(pg, '#panel-settings .group-head', 'Why the score moved'); },
  weights:  async pg => { await SCREENS.about(pg); await clickText(pg, '#panel-settings .group-head', 'What the score is made of'); },
  /* Train under the session: the card on top of the stack at the top of the screen, then the
     change made to today, Warm-up, Cooldown and Change today's plan; that row's sheet (day options);
     the injury check the card's Accept opens; the log sheet's ⋯ on the first lift. */
  trainrows: async pg => { await tab('insights')(pg); await pg.evaluate(() => { const c = document.querySelector('#recommendationCards .rec-card'); window.scrollTo(0, c.getBoundingClientRect().top + window.scrollY - 150); }); await pg.waitForTimeout(800); },
  dayopts:  async pg => { await tab('insights')(pg); await pg.evaluate(() => openDayActions(todayStr)); await pg.waitForTimeout(1200); },
  injurycheck: async pg => { await tab('insights')(pg); await pg.evaluate(() => openInjuryCheckSheet()); await pg.waitForTimeout(1200); },
  logmenu:  async pg => { await SCREENS.loglifts(pg); await pg.evaluate(() => { const b = document.querySelector('#logSheet .st-more'); b.click(); }); await pg.waitForTimeout(600);
    await pg.evaluate(() => document.querySelector('#logSheet .lf-menu').scrollIntoView({ block: 'center' })); await pg.waitForTimeout(400); },
  /* A run and a stretch session logged from Train: the type pill, then the card's button. The run with
     5 km in 27.5 min typed in; the stretching flow with its first stretch done. */
  logrun:   async pg => { await tab('insights')(pg); await pg.evaluate(() => document.querySelector('#todaySessionTypePills .type-btn[data-type="run"]').click()); await pg.waitForTimeout(1000);
    await pg.evaluate(() => document.querySelector('.s2-hero .go').click()); await pg.waitForTimeout(1500);
    await pg.evaluate(() => { const s = (id, v) => { const e = document.getElementById(id); e.value = v; e.dispatchEvent(new Event('input', { bubbles: true })); e.dispatchEvent(new Event('change', { bubbles: true })); }; s('weekRunType', 'tempo'); s('weekRunDistance', '5'); s('weekRunActualDuration', '27.5'); }); await pg.waitForTimeout(600); },
  logstretch: async pg => { await tab('insights')(pg); await pg.evaluate(() => document.querySelector('#todaySessionTypePills .type-btn[data-type="mobility"]').click()); await pg.waitForTimeout(1000);
    await pg.evaluate(() => document.querySelector('.s2-hero .go').click()); await pg.waitForTimeout(1500);
    await pg.evaluate(() => document.querySelector('.s2-flow [data-fl="done"]').click()); await pg.waitForTimeout(600); },
  /* The launch curtain held on its settled frame (900 ms: the letters are in by 840, the push
     starts at 940), which is the launch image's picture. Its timers past 900 ms are not set, and
     the sample's calm setting (which skips the curtain) is set aside for the call. */
  launch:   async pg => { await pg.evaluate(() => { const st = window.setTimeout, calm = localStorage.getItem('eyes:calm');
      window.setTimeout = (f, ms, ...a) => ms > 900 ? 0 : st(f, ms, ...a); localStorage.removeItem('eyes:calm');
      try { window.__curtain(); } finally { window.setTimeout = st; if (calm != null) localStorage.setItem('eyes:calm', calm); }
      document.querySelectorAll('#curtain, #curtain *').forEach(e => e.getAnimations().forEach(a => { a.pause(); a.currentTime = 900; })); });
    await pg.waitForTimeout(300); },
  programmore: async pg => { await SCREENS.program(pg); await pg.evaluate(() => { const d = document.querySelector('details.week-more'); d.open = true; }); await pg.waitForTimeout(500);
    await pg.evaluate(() => { let p = document.querySelector('details.week-more'); while (p && !(p.scrollHeight > p.clientHeight + 4 && /auto|scroll/.test(getComputedStyle(p).overflowY))) p = p.parentElement;
      if (p) p.scrollTop = p.scrollHeight; else window.scrollTo(0, document.body.scrollHeight); }); await pg.waitForTimeout(600); },
};
/* Clicks the first visible element under `sel` whose text starts with `text`. */
async function clickText(pg, sel, text) {
  const ok = await pg.evaluate(({ sel, text }) => {
    const el = [...document.querySelectorAll(sel)].find(b => b.offsetParent !== null && b.textContent.trim().startsWith(text));
    if (el) el.click(); return !!el;
  }, { sel, text });
  if (!ok) console.log(`  no "${text}" under ${sel}`);
  await pg.waitForTimeout(1000);
}
/* Starts the rain and stops every piece `ms` into it (each piece's own delay counts from the start). */
async function holdRain(pg, ms) {
  await pg.evaluate(ms => { celebrate({ haptic: false }); document.querySelectorAll('.celebrate-rain i').forEach(e => e.getAnimations().forEach(a => { a.pause(); a.currentTime = ms; })); }, ms);
  await pg.waitForTimeout(300);
}
/* Shots of motion held part way: no fast-forwarding of running animations for these. */
const HELD = new Set(['confetti', 'confettilate', 'done', 'launch']);
/* Screens shot with nothing stored (only the theme and text size), not the sample. */
const EMPTY = new Set(['onboarding']);

execSync('node tools/build-web.mjs', { stdio: 'inherit' });
const www = readFileSync('www/index.html');
const md5 = b => createHash('md5').update(b).digest('hex');

/* A server already on PORT is used only if it serves this build. */
let port = process.env.PORT || '8899', server = null;
try {
  const r = await fetch(`http://127.0.0.1:${port}/index.html`);
  if (md5(Buffer.from(await r.arrayBuffer())) !== md5(www)) throw new Error('different build');
} catch (e) {
  port = await new Promise(res => { const s = net.createServer(); s.listen(0, () => { const p = s.address().port; s.close(() => res(String(p))); }); });
  server = spawn('python3', ['-m', 'http.server', port, '--bind', '127.0.0.1'], { cwd: 'www', stdio: 'ignore' });
  for (let i = 0; i < 50; i++) { try { await fetch(`http://127.0.0.1:${port}/index.html`); break; } catch (e) { await new Promise(r => setTimeout(r, 200)); } }
}

const sample = readFileSync('spec/backup-sample.json', 'utf8');
const b = await chromium.launch({ executablePath: process.env.CHROME || '/opt/pw-browsers/chromium' });

async function shoot(theme, name) {
  const ctx = await b.newContext({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 2, timezoneId: 'Australia/Brisbane' });
  /* Nothing leaves the machine: the cloud sync is not asked, and Inter comes from the fonts
     installed here (the page's Google Fonts link is refused), so every run renders the same. */
  await ctx.route(u => !/^http:\/\/127\.0\.0\.1[:/]/.test(String(u)), r => r.abort());
  const pg = await ctx.newPage();
  const errs = []; pg.on('pageerror', e => errs.push(String(e)));
  await pg.clock.setFixedTime(new Date(SPEC_TODAY));
  await pg.goto(`http://127.0.0.1:${port}/index.html`);
  await pg.waitForTimeout(3500);
  /* The app's Bulk Import, minus its snapshot and its result line. */
  await pg.evaluate(async ({ text, theme, empty }) => {
    const res = await window.storage.list('');
    for (const k of (res && res.keys) || []) await window.storage.delete(k);
    const data = empty ? {} : JSON.parse(text);
    for (const k of Object.keys(data)) await window.storage.set(k, storageValueFor(data[k]));
    await window.storage.set('studio:mode', theme);
    await window.storage.set('appearance:textScale', '1');
  }, { text: sample, theme, empty: EMPTY.has(name) });
  await pg.reload();
  await pg.waitForTimeout(3500);
  await SCREENS[name](pg);
  /* No blinking caret, no running animation in the shot. */
  await pg.addStyleTag({ content: '*,*::before,*::after{caret-color:transparent !important;animation-play-state:paused !important;transition:none !important}' });
  await pg.waitForTimeout(300);
  const png = await pg.screenshot(HELD.has(name) ? {} : { animations: 'disabled' });
  await ctx.close();
  if (errs.length) console.log(`${name}-${theme} page errors:`, errs.slice(0, 3));
  return png;
}

const want = process.argv.slice(2).filter(a => SCREENS[a]);
const names = want.length ? want : Object.keys(SCREENS);
mkdirSync(OUT, { recursive: true });
try {
  for (const theme of THEMES) for (const name of names) {
    const png = await shoot(theme, name);
    writeFileSync(`${OUT}/${name}-${theme}.png`, png);
    console.log(`${OUT}/${name}-${theme}.png`);
  }
  /* The self-check: the first screen again must come out the same. */
  const again = await shoot(THEMES[0], names[0]);
  if (md5(again) !== md5(readFileSync(`${OUT}/${names[0]}-${THEMES[0]}.png`))) { console.error('NOT DETERMINISTIC'); process.exitCode = 1; }
  else console.log('deterministic: yes');
} finally {
  await b.close();
  if (server) server.kill();
}
