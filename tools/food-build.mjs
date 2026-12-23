// Makes native/App/Resources/foods.json, Fuel's food list, from tools/food/usda.json (fresh foods and basics, public
// domain; tools/food-seed.mjs builds it) and tools/food/packs.txt (packaged foods, read off the pack).
//   node tools/food-build.mjs            check every pack line and that the app's file is current
//   node tools/food-build.mjs --write    write the app's file
import { readFileSync, writeFileSync } from "node:fs";
const root = new URL("..", import.meta.url).pathname, bad = [], out = [], names = new Set();
for (const f of JSON.parse(readFileSync(root + "tools/food/usda.json", "utf8")).foods) { out.push({ id: f.id, name: f.name, kcal: f.kcal, p: f.p, c: f.c, f: f.f, serves: f.serves }); names.add(f.name.toLowerCase()); }
const basics = out.length;
for (const line of readFileSync(root + "tools/food/packs.txt", "utf8").split("\n")) {
  if (!line.trim() || line.startsWith("#")) continue;
  const r = line.split("|").map(s => s.trim()), [name, kj, p, c, f, fib, serves, where, seen] = r;
  if (r.length !== 9) { bad.push(`${name}: ${r.length} columns`); continue; }
  const [KJ, P, C, F, B] = [kj, p, c, f, fib || 0].map(Number);
  if ([KJ, P, C, F, B].some(x => !Number.isFinite(x) || x < 0) || [kj, p, c, f].includes("")) bad.push(`${name}: a figure is missing`);
  if (P + C + F + B > 100.5) bad.push(`${name}: more than 100 g in 100 g`);
  // The panel's energy against its own parts (17 kJ a gram of protein and carbs, 37 fat, 8 fibre).
  const sum = 17 * P + 17 * C + 37 * F + 8 * B, off = Math.abs(sum - KJ) / KJ;
  if (off > 0.08 && Math.abs(sum - KJ) > 5) bad.push(`${name}: ${KJ} kJ but the parts make ${Math.round(sum)}`);
  if (names.has(name.toLowerCase())) bad.push(`${name}: twice`); names.add(name.toLowerCase());
  if (!where || !/^\d{4}-\d\d-\d\d$/.test(seen)) bad.push(`${name}: no source or date`);
  const s = serves.split(",").map(x => { const [n, g] = x.split("="); return { name: (n || "").trim(), g: Number(g) }; });
  if (s.some(x => !x.name || !(x.g > 0))) bad.push(`${name}: serves`);
  out.push({ id: 800000000 + out.length - basics + 1, name, kcal: Math.round(KJ / 4.184), p: P, c: C, f: F, serves: s }); }
if (bad.length) { console.error(bad.join("\n")); process.exit(1); }
const json = JSON.stringify({ foods: out }) + "\n", path = root + "native/App/Resources/foods.json";
if (process.argv.includes("--write")) writeFileSync(path, json);
else { let now = ""; try { now = readFileSync(path, "utf8"); } catch {}
  if (now !== json) { console.error("foods.json is out of date: node tools/food-build.mjs --write"); process.exit(1); } }
console.log(`${basics} fresh foods and basics, ${out.length - basics} from packs, ${json.length} bytes`);
