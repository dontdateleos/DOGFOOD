/* App Store screenshots: six app screens in a phone frame with a short caption.
 *
 *   node tools/build-appstore-shots.mjs <screens dir> [out dir]
 *
 * <screens dir> holds the CI screens job's shots (python3 tools/screens-from-log.py <log> <dir>),
 * 780 x 1688 each. Writes docs/appstore/shots/<n>-<name>-6.9.png (1320 x 2868) and
 * <n>-<name>-6.7.png (1290 x 2796). Each screen is resized once with Lanczos (Pillow) to the exact
 * pixels it fills, so the browser draws it 1:1. Each frame is its tab's poster colour (docs/swift/LOOK.md),
 * logging is ink. Inter ExtraLight captions, the mark's four tiles from tools/art/uptempo-icon.svg.
 */
import { chromium } from 'playwright';
import { execFileSync } from 'child_process';
import { mkdirSync, mkdtempSync, readFileSync } from 'fs';
import { tmpdir } from 'os';
import path from 'path';

const root = path.resolve(path.dirname(new URL(import.meta.url).pathname), '..');
const src = process.argv[2];
if (!src) { console.error('usage: node tools/build-appstore-shots.mjs <screens dir>'); process.exit(1); }
const out = process.argv[3] || path.join(root, 'docs/appstore/shots');
mkdirSync(out, { recursive: true });

export const SHOTS = [
  { name: 'train', bg: '#7D17F5', fg: '#FFFFFF', screen: 'storetrain', theme: 'white', caption: ['Today\u2019s session,', 'ready'] },
  { name: 'recover', bg: '#3F8CF6', fg: '#FFFFFF', screen: 'storerecover', theme: 'black', caption: ['It knows how', 'you slept'] },
  { name: 'log', bg: '#0A0A0A', fg: '#FFFFFF', screen: 'storeloglifts', theme: 'white', caption: ['Last time,', 'and today'] },
  { name: 'fuel', bg: '#FF5A1F', fg: '#0A0A0A', screen: 'storefuel', theme: 'black', caption: ['Enough for the', 'day\u2019s work'] },
  { name: 'plan', bg: '#A9FC4F', fg: '#0A0A0A', screen: 'storebuild', theme: 'white', caption: ['One goal,', 'week by week'] },
  { name: 'progress', bg: '#D739EE', fg: '#FFFFFF', screen: 'storetrack', theme: 'black', caption: ['Slowly,', 'then clearly'] },
];
const icon = readFileSync(path.join(root, 'tools/art/uptempo-icon.svg'), 'utf8');
const mark = fill => `<svg xmlns="http://www.w3.org/2000/svg" viewBox="182 182 660 660">${icon.match(/<g fill="#F3F0E8">(.*?)<\/g>/s)[0].replace('#F3F0E8', fill)}</svg>`;
const SIZES = [{ tag: '6.9', w: 1320, h: 2868 }, { tag: '6.7', w: 1290, h: 2796 }];

const font = f => `data:font/ttf;base64,${readFileSync(path.join(root, 'native/App/Resources/Fonts', f)).toString('base64')}`;
const fonts = `@font-face{font-family:Inter;font-weight:200;src:url(${font('Inter-ExtraLight.ttf')})}
@font-face{font-family:Inter;font-weight:300;src:url(${font('Inter-Light.ttf')})}
@font-face{font-family:Inter;font-weight:500;src:url(${font('Inter-Medium.ttf')})}`;

const tmp = mkdtempSync(path.join(tmpdir(), 'appstore-'));
const browser = await chromium.launch();
for (const [i, s] of SHOTS.entries()) {
  const file = path.join(src, `${s.screen}-${s.theme}.png`);
  const { bg, fg } = s;
  for (const z of SIZES) {
    const k = z.w / 1320;
    const px = v => Math.round(v * k);
    const scrW = px(960), scrH = Math.round(scrW * 1688 / 780), bez = px(16), rad = px(118);
    const sized = path.join(tmp, `${s.screen}-${s.theme}-${scrW}.png`);
    execFileSync('python3', ['-I', '-c',
      'import sys;from PIL import Image;Image.open(sys.argv[1]).convert("RGB").resize((int(sys.argv[3]),int(sys.argv[4])),Image.LANCZOS).save(sys.argv[2])',
      file, sized, String(scrW), String(scrH)]);
    const img = `data:image/png;base64,${readFileSync(sized).toString('base64')}`;
    const html = `<!doctype html><html><head><style>${fonts}
*{margin:0;padding:0;box-sizing:border-box}
html,body{width:${z.w}px;height:${z.h}px;background:${bg};overflow:hidden}
.mark{position:absolute;left:${px(110)}px;top:${px(148)}px;width:${px(84)}px}
.mark svg{display:block;width:100%;height:auto}
.n{position:absolute;right:${px(110)}px;top:${px(158)}px;font:500 ${px(30)}px/1 Inter;letter-spacing:${px(6)}px;color:${fg};opacity:.55}
h1{position:absolute;left:${px(104)}px;top:${px(272)}px;font:200 ${px(118)}px/1.04 Inter;letter-spacing:${-px(3)}px;color:${fg}}
.phone{position:absolute;left:${(z.w - scrW) / 2 - bez}px;bottom:${px(90)}px;padding:${bez}px;border-radius:${rad + bez}px;
  background:${bg === '#0A0A0A' ? '#1C1C1C' : '#0A0A0A'}}
.phone img{display:block;width:${scrW}px;height:${scrH}px;border-radius:${rad}px}
</style></head><body>
<div class="mark">${mark(fg)}</div>
<div class="n">0${i + 1}</div>
<h1>${s.caption.join('<br>')}</h1>
<div class="phone"><img src="${img}"></div>
</body></html>`;
    const page = await browser.newPage({ viewport: { width: z.w, height: z.h }, deviceScaleFactor: 1 });
    await page.setContent(html);
    await page.evaluate(() => document.fonts.ready);
    const dest = path.join(out, `${i + 1}-${s.name}-${z.tag}.png`);
    await page.screenshot({ path: dest, omitBackground: false });
    await page.close();
    console.log(dest);
  }
}
await browser.close();
