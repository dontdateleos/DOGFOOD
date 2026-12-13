/* The launch screens: the two-slab logo with "pacemade" under it, solid, on the paper ground with
 * the app's contour rings (and the same on black for dark mode).
 *
 *   node tools/build-launch.mjs        (needs playwright; no server)
 *
 * Writes the iPhone app's launch images (ios/.../Splash.imageset: one 2732px square that iOS
 * fills the screen with, centre-cropped; paper and dark) and the home-screen web app's per-phone
 * images (splash/splash-<w>x<h>.png), and re-stamps their links in index.html.
 *
 * The lockup is drawn from the same paths the animated curtain in index.html uses
 * (A and B slabs, tools/art/wordmark.json letters), so the picture iOS shows first and the
 * animation that takes over from it are the same picture.
 */
import { chromium } from 'playwright';
import { readFileSync, writeFileSync } from 'fs';
import { createHash } from 'crypto';
import { fileURLToPath } from 'url';
import { dirname, join } from 'path';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..');
const EXEC = process.env.CHROME || '/opt/pw-browsers/chromium';
const A = 'M161.0 222.0Q145.0 222.0 152.9 208.1L242.5 48.8Q270.0 0.0 326.0 0.0L783.0 0.0Q799.0 0.0 791.1 13.9L682.8 206.3Q674.0 222.0 660.3 210.3L583.3 144.5Q578.0 140.0 572.7 144.5L498.7 207.7Q482.0 222.0 465.3 207.7L391.3 144.5Q386.0 140.0 380.7 144.5L306.7 207.7Q290.0 222.0 268.0 222.0Z';
const B = 'M16.0 482.0Q0.0 482.0 7.9 468.1L97.5 308.8Q125.0 260.0 181.0 260.0L638.0 260.0Q654.0 260.0 646.1 273.9L537.8 466.3Q529.0 482.0 515.3 470.3L438.3 404.5Q433.0 400.0 427.7 404.5L353.7 467.7Q337.0 482.0 320.3 467.7L246.3 404.5Q241.0 400.0 235.7 404.5L161.7 467.7Q145.0 482.0 123.0 482.0Z';
const WORD = JSON.parse(readFileSync(join(ROOT, 'tools/art/wordmark.json'), 'utf8'));
/* The startup animation (index.html, THE LAUNCH CURTAIN) fades the logo up from nothing, so the picture iOS shows first is the bare
   ground and rings. Set to true for a picture that already has the lockup on it, if the animation changes to start from one. */
const LOCKUP = false;
const GH = 776.8;                 // the lockup is 799 wide and this tall, in logo units
const SCREENS = [[440,956,3],[430,932,3],[428,926,3],[420,912,3],[414,896,3],[414,896,2],[414,736,3],[402,874,3],[393,852,3],[390,844,3],[375,812,3],[375,667,2]];
const PAPER = '#E9E7E2', DARK = '#0B0B0B', INK = '#111111', LIGHT = '#EFEDE8';
/* Logo is 30% of the screen's height wide, as the curtain draws it; on the 2732 square the
   screen's height is the square's height (iOS fills by height). */
const page = (W, H, dark, scr)=> {
  const ink = dark ? LIGHT : INK, bg = dark ? DARK : PAPER;
  const lw = scr * 0.24, k = lw / 799, gh = GH * k;
  const sc = Math.max(W, H) / 2732, ox = (W - 2732 * sc) / 2, oy = (H - 2732 * sc) / 2;
  let rings = ''; for (let i = 1; i <= 16; i++) rings += `<ellipse cx="${ox + 2397 * sc}" cy="${oy + 418 * sc}" rx="${224 * i * sc}" ry="${187 * i * sc}"/>`;
  return `<style>html,body{margin:0;height:100%;background:${bg}}svg{position:absolute;left:0;top:0}</style>
  <svg width="${W}" height="${H}" fill="none" stroke="${ink}" stroke-opacity="${dark ? .07 : .05}" stroke-width="${Math.max(.8, 2 * sc)}">${rings}</svg>
  ${LOCKUP ? `<svg width="${W}" height="${H}" style="fill:${ink}"><g transform="translate(${(W - lw) / 2} ${(H - gh) / 2}) scale(${k})"><path d="${A}"/><path d="${B}"/>${WORD.letters.map(d => `<path d="${d}"/>`).join('')}</g></svg>` : ''}`;
};
const browser = await chromium.launch({ executablePath: EXEC });
const p = await browser.newPage({ deviceScaleFactor: 1 });
const shot = async (W, H, dark, scr) => { await p.setViewportSize({ width: W, height: H }); await p.setContent(page(W, H, dark, scr)); await p.waitForTimeout(80); return p.screenshot(); };
const SET = join(ROOT, 'ios/App/App/Assets.xcassets/Splash.imageset');
const out = [];
for (const [w, h, dpr] of SCREENS) out.push({ name: `splash-${w * dpr}x${h * dpr}.png`, png: await shot(w * dpr, h * dpr, false, h * dpr) });
const square = await shot(2732, 2732, false, 2732);
const squareDark = await shot(2732, 2732, true, 2732);
await browser.close();
for (const o of out) writeFileSync(join(ROOT, 'splash', o.name), o.png);
for (const f of ['splash-2732x2732.png', 'splash-2732x2732-1.png', 'splash-2732x2732-2.png']) writeFileSync(join(SET, f), square);
for (const f of ['splash-dark.png', 'splash-dark-1.png', 'splash-dark-2.png']) writeFileSync(join(SET, f), squareDark);
const STAMP = createHash('sha1').update(square).digest('hex').slice(0, 8);
const file = join(ROOT, 'index.html');
let html = readFileSync(file, 'utf8');
const n = (html.match(/splash\/splash-\d+x\d+\.png\?v=[a-f0-9]+/g) || []).length;
if (!n) throw new Error('no launch image links found to stamp');
html = html.replace(/(splash\/splash-\d+x\d+\.png)\?v=[a-f0-9]+/g, `$1?v=${STAMP}`);
writeFileSync(file, html);
console.log(`v=${STAMP} · ${out.length} web launch images · app launch images 2732² (paper + dark) · ${n} links re-stamped`);
