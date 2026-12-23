// Checks tools/food/foods.txt (our own list) and, with --write, makes native/App/Resources/foods.json.
// Until that file is in the app, food search and everything about it stays hidden.
//   node tools/food-build.mjs            check every line
//   node tools/food-build.mjs --write    and write the app's file
import { readFileSync, writeFileSync } from "node:fs";
const root = new URL("..", import.meta.url).pathname, bad = [], out = [], names = new Set();
for (const line of readFileSync(root + "tools/food/foods.txt", "utf8").split("\n")) {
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
  out.push({ id: out.length + 1, name, kcal: Math.round(KJ / 4.184), p: P, c: C, f: F, serves: s }); }
if (bad.length) { console.error(bad.join("\n")); process.exit(1); }
if (process.argv.includes("--write")) writeFileSync(root + "native/App/Resources/foods.json", JSON.stringify({ foods: out }) + "\n");
console.log(`${out.length} foods, all sums within 8%`);
