/* The launch screens, to match the icon (2026.12.18): the Uptempo mark over its name, on ink, so opening the app
 * carries straight on from the icon you tapped. (Was the Pacemade slabs on paper; before that the piñata on peach.)
 *
 *   node tools/build-launch.mjs        (needs playwright; no server)
 *
 * Writes the iPhone app's launch image (ios/.../Splash.imageset, one 2732px square that
 * iOS fills the screen with, centre-cropped) and the home-screen web app's per-phone launch
 * images (splash/splash-<w>x<h>.png), and re-stamps their links in index.html so a phone that
 * cached the old ones fetches these. Replaces what build-splash.mjs made (the wordmark on black) and the Pacemade slabs on paper.
 */
import { chromium } from 'playwright';
import { readFileSync, writeFileSync } from 'fs';
import { createHash } from 'crypto';
import { fileURLToPath } from 'url';
import { dirname, join } from 'path';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..');
const EXEC = process.env.CHROME || '/opt/pw-browsers/chromium';
/* UPTEMPO (2026.12.18): the mark over the name on ink, so opening the app carries straight on
   from the icon. Since 2026.12.20 the mark is the icon's own contour lines, cream like the name
   (tools/art/uptempo-contours.json), whole: the curtains start on this picture and redraw them. The name is Archivo ExtraBold, narrow and upright (tools/art/fonts,
   OFL) as outlines (tools/art/uptempo-word.json), so this picture, the web app's launch curtain
   and the Swift app's are the same drawing and neither app loads the font. */
import { lockupInner, LOCKUP, INK } from './uptempo-mark.mjs';
// Same sizes as build-splash.mjs: every iPhone screen iOS might match exactly.
const SCREENS = [[440,956,3],[430,932,3],[428,926,3],[420,912,3],[414,896,3],[414,896,2],[414,736,3],[402,874,3],[393,852,3],[390,844,3],[375,812,3],[375,667,2]];
/* The lockup's scale: 1000 of its units are 56% of the screen's width (the name runs a little
   wider), centred, lifted by 2% of the screen's height (the optical centre). On the square image
   iOS crops to the screen, that width is taken from a phone-shaped centre slice. The curtains
   (index.html, native/App/LaunchCurtain.swift) place it by the same rule. */
const FRAC = 0.56, LIFT = 0.02;
const page = (W, H, lockW, mark)=>{
  const k = lockW / 1000, w = LOCKUP.w * k, h = LOCKUP.h * k;
  const x = (W - w) / 2, y = (H - h) / 2 - H * LIFT;
  return `<style>html,body{margin:0;height:100%;background:${INK}}svg{position:absolute;left:0;top:0}</style>
  <svg width="${W}" height="${H}" viewBox="0 0 ${W} ${H}"><g transform="translate(${x.toFixed(2)} ${y.toFixed(2)}) scale(${k.toFixed(6)})">${lockupInner(mark ? { mark } : {})}</g></svg>`;
};

const browser = await chromium.launch({ executablePath: EXEC });
const p = await browser.newPage({ deviceScaleFactor: 1 });
const out = [];
for (const [w, h, dpr] of SCREENS) {
  const W = w * dpr, H = h * dpr;
  await p.setViewportSize({ width: W, height: H });
  await p.setContent(page(W, H, Math.round(W * FRAC)));
  await p.waitForTimeout(120);
  out.push({ name: `splash-${W}x${H}.png`, png: await p.screenshot() });
}
// The app's launch image: 2732 square, iOS aspect-fills and centre-crops it, so the lockup is
// sized against a 9:19.5 slice of it.
await p.setViewportSize({ width: 2732, height: 2732 });
// Since 2026.12.21 the Swift app's picture is the name alone (the mark in ink, so unseen): its
// curtain draws the mark in, line by line (native LaunchMotion). The web images keep the mark.
await p.setContent(page(2732, 2732, Math.round(2732 * 9 / 19.5 * FRAC), INK));
await p.waitForTimeout(200);
const square = await p.screenshot();
await browser.close();

for (const o of out) writeFileSync(join(ROOT, 'splash', o.name), o.png);
const SET = join(ROOT, 'ios/App/App/Assets.xcassets/Splash.imageset');
// The dark-appearance slots get the same picture: the launch is ink in both themes.
for (const f of ['splash-2732x2732.png', 'splash-2732x2732-1.png', 'splash-2732x2732-2.png', 'splash-dark.png', 'splash-dark-1.png', 'splash-dark-2.png']) writeFileSync(join(SET, f), square);

const STAMP = createHash('sha1').update(square).digest('hex').slice(0, 8);
const file = join(ROOT, 'index.html');
let html = readFileSync(file, 'utf8');
const n = (html.match(/splash\/splash-\d+x\d+\.png\?v=[a-f0-9]+/g) || []).length;
if (!n) throw new Error('no launch image links found to stamp');
html = html.replace(/(splash\/splash-\d+x\d+\.png)\?v=[a-f0-9]+/g, `$1?v=${STAMP}`);
writeFileSync(file, html);
console.log(`v=${STAMP} · ${out.length} web launch images · app launch image 2732² · ${n} links re-stamped`);
