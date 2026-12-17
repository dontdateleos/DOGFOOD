/* FIGURES (WEB) — contact sheets of every exercise figure as the current app draws it, to match the
   Swift figures against (docs/swift/PLAN.md, step 4: "figure contact sheets match").

   Every id PM.ids() lists, in its order, at the end of its move (k = 1), drawn large and in full
   (as the log sheet and How-to show it), 9 across and 9 down a page (120 x 120 each, the id
   under it), so 405 figures make 5 pages. In White and Studio Black: the page is the app with
   studio:mode set, so ink and card are the theme's own.

     docs/swift/screens/figures/web-<page>-<theme>.png      page 0-5, theme white | black

   Page 0 is a closer look: nine figures of different rigs, halfway through the move, 360 x 360
   each (3 x 3), so dots, rims and masks can be checked one by one.

   The Swift app draws the same pages (launch argument -PMScreen figures, native.yml) and
   tools/figures-compare.py puts the two side by side.
   Needs the app built and served (node tools/build-web.mjs; cd www && python3 -m http.server 8899).
   Run:  node tools/figures-web.mjs */
import { chromium } from 'playwright';
import { mkdirSync, writeFileSync } from 'fs';

const PORT = process.env.PORT || '8899';
const OUT = 'docs/swift/screens/figures';
export const COLS = 9, ROWS = 9, CELL = 120, LABEL = 16;
export const DETAIL = ['back_squat', 'deadlift', 'kettlebell_swing', 'lateral_raise', 'pull_up', 'sprint_acceleration', 'landmine_rotation', 'd_cat_cow', 'd_jrope'];
mkdirSync(OUT, { recursive: true });
const b = await chromium.launch({ executablePath: process.env.CHROME || '/opt/pw-browsers/chromium' });
try {
  for (const theme of ['white', 'black']) {
    const ctx = await b.newContext({ viewport: { width: COLS * CELL, height: ROWS * (CELL + LABEL) }, deviceScaleFactor: 1, timezoneId: 'Australia/Brisbane' });
    await ctx.route(u => !/^http:\/\/127\.0\.0\.1[:/]/.test(String(u)), r => r.abort());
    const pg = await ctx.newPage();
    await pg.clock.setFixedTime(new Date('2026-06-17T07:30:00+10:00'));
    await pg.goto(`http://127.0.0.1:${PORT}/index.html`);
    await pg.waitForTimeout(2500);
    await pg.evaluate(async theme => { await window.storage.set('studio:mode', theme); }, theme);
    await pg.reload();
    await pg.waitForTimeout(3000);
    const n = await pg.evaluate(() => PM.ids().length);
    const pages = Math.ceil(n / (COLS * ROWS));
    for (let p = 0; p <= pages; p++) {
      /* Page 0: the closer look (3 x 3 at 360, k = 0.5); pages 1..: every figure (9 x 9 at 120, k = 1). */
      const g = p === 0 ? { cols: 3, cell: 360, k: 0.5 } : { cols: COLS, cell: CELL, k: 1 };
      await pg.evaluate(({ p, g, COLS, ROWS, LABEL, DETAIL }) => {
        const ids = p === 0 ? DETAIL : PM.ids().slice((p - 1) * COLS * ROWS, p * COLS * ROWS);
        let host = document.getElementById('figsheet');
        if (!host) { host = document.createElement('div'); host.id = 'figsheet'; document.body.appendChild(host); }
        host.setAttribute('style', `position:fixed;left:0;top:0;z-index:2147483647;width:${COLS * 120}px;height:${ROWS * (120 + LABEL)}px;display:grid;grid-template-columns:repeat(${g.cols},${g.cell}px);grid-auto-rows:${g.cell + LABEL}px;background:var(--st-paper);margin:0;padding:0`);
        host.innerHTML = ids.map((id, i) => `<div style="width:${g.cell}px;height:${g.cell + LABEL}px;overflow:hidden">`
          + `<span class="pmfig" style="display:block;width:${g.cell}px;height:${g.cell}px">${PM.svg(id, g.k, { uid: 'c' + i })}</span>`
          + `<div style="height:${LABEL}px;font:500 10px/12px Inter,sans-serif;letter-spacing:0;text-align:center;color:var(--st-ink);opacity:.62;white-space:nowrap;overflow:hidden">${id}</div></div>`).join('');
      }, { p, g, COLS, ROWS, LABEL, DETAIL });
      await pg.waitForTimeout(300);
      const png = await pg.screenshot({ clip: { x: 0, y: 0, width: COLS * CELL, height: ROWS * (CELL + LABEL) } });
      writeFileSync(`${OUT}/web-${p}-${theme}.png`, png);
      console.log(`${OUT}/web-${p}-${theme}.png`);
    }
    await ctx.close();
  }
} finally { await b.close(); }
