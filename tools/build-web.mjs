/* Copies the web app into www/, the folder Capacitor bundles into the iPhone app.
   The app is one file plus its icons, manifest, service worker and launch images; everything
   else in the repo (tools, spec, the native project itself) stays out of the bundle.
   Run: node tools/build-web.mjs   (or npm run ios:sync, which also copies it into Xcode) */
import { cpSync, mkdirSync, rmSync, existsSync, readFileSync, writeFileSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..');
const OUT = join(ROOT, 'www');
const FILES = ['index.html', 'sw.js', 'manifest.webmanifest', 'icon-512.png', 'icon-512-maskable.png', 'apple-touch-icon.png'];
const DIRS = ['splash', 'mascot', 'shell'];

rmSync(OUT, { recursive: true, force: true });
mkdirSync(OUT, { recursive: true });
for (const f of FILES) if (existsSync(join(ROOT, f))) cpSync(join(ROOT, f), join(OUT, f));
for (const d of DIRS) if (existsSync(join(ROOT, d))) cpSync(join(ROOT, d), join(OUT, d), { recursive: true });
console.log('www/ built:', [...FILES, ...DIRS].filter(f => existsSync(join(ROOT, f))).join(', '));

/* The bundled copy drops comments from the inline scripts and styles (about a third of the file). The source keeps them; only
   www/index.html is trimmed, so the phone parses less on every launch. Skipped if acorn is not installed or anything fails to parse. */
try {
  const acorn = await import('acorn');
  const path = join(OUT, 'index.html');
  let html = readFileSync(path, 'utf8'), before = html.length, bad = 0;
  html = html.replace(/(<script(?![^>]*\bsrc=)([^>]*)>)([\s\S]*?)(<\/script>)/g, (all, open, attrs, code, close) => {
    if (/type=["']?(application\/json|text\/template)/.test(attrs)) return all;
    const cuts = [];
    try { acorn.parse(code, { ecmaVersion: 'latest', onComment: (block, text, start, end) => cuts.push([start, end, block && text.includes('\n')]) }); }
    catch (e) { bad++; return all; }
    let out = code;
    for (let i = cuts.length - 1; i >= 0; i--) { const [a, b, nl] = cuts[i]; out = out.slice(0, a) + (nl ? '\n' : (out.slice(a, a + 2) === '/*' ? ' ' : '')) + out.slice(b); }
    return open + out + close;
  });
  html = html.replace(/(<style[^>]*>)([\s\S]*?)(<\/style>)/g, (all, open, css, close) => open + css.replace(/\/\*[\s\S]*?\*\//g, '') + close);
  writeFileSync(path, html);
  console.log(`trimmed index.html ${(before / 1048576).toFixed(2)} MB -> ${(html.length / 1048576).toFixed(2)} MB${bad ? ` (${bad} scripts left as they were)` : ''}`);
} catch (e) { console.log('comment trim skipped:', e.message.split('\n')[0]); }
