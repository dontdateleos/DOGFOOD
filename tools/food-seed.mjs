// Fuel's food list, from USDA FoodData Central (public domain, CC0). Runs in CI (the owner's OK,
// 2026-12-23): the two public files are fetched there. Two steps:
//   node tools/food-seed.mjs find    for each line of tools/food/staples.txt, print USDA's closest
//                                    entries (Foundation Foods first, then SR Legacy) to choose from
//   node tools/food-seed.mjs build   print the foods chosen in tools/food/picks.json as the app's
//                                    list (per 100 g: kcal, protein, carbs, fat; serves in grams)
import { execSync } from "node:child_process";
import { readFileSync, readdirSync } from "node:fs";
const MODE = process.argv[2] || "find";
const BASE = "https://fdc.nal.usda.gov/fdc-datasets/";
async function exists(url) { try { const r = await fetch(url, { method: "HEAD" }); return r.ok; } catch { return false; } }
async function locate(kind) {
  // The download page names the newest file; if it cannot be read, try the known names.
  try { const page = await (await fetch("https://fdc.nal.usda.gov/download-datasets")).text();
    const m = [...page.matchAll(new RegExp(`FoodData_Central_${kind}_json_[0-9-]+\\.zip`, "g"))].map(x => x[0]).sort().pop();
    if (m) return BASE + m; } catch {}
  const names = kind === "sr_legacy_food" ? ["2021-10-28", "2018-04"] : [];
  if (kind === "foundation_food") for (const ym of ["2026-10", "2026-11", "2026-04", "2025-12", "2025-10", "2025-04"]) for (let d = 31; d >= 1; d--) names.push(`${ym}-${String(d).padStart(2, "0")}`);
  for (const n of names) { const u = `${BASE}FoodData_Central_${kind}_json_${n}.zip`; if (await exists(u)) return u; }
  throw new Error(`Could not find the ${kind} file`); }
async function load(kind) {
  const url = await locate(kind); console.error(`fetching ${url}`);
  execSync(`mkdir -p /tmp/fdc/${kind} && curl -sL -o /tmp/fdc/${kind}.zip "${url}" && unzip -o -q /tmp/fdc/${kind}.zip -d /tmp/fdc/${kind}`);
  const file = readdirSync(`/tmp/fdc/${kind}`).find(f => f.endsWith(".json"));
  const j = JSON.parse(readFileSync(`/tmp/fdc/${kind}/${file}`, "utf8"));
  return { url, foods: Object.values(j)[0] }; }
const amount = (f, ...numbers) => { for (const n of numbers) { const x = (f.foodNutrients || []).find(q => q.nutrient && String(q.nutrient.number) === n && q.amount != null); if (x) return x.amount; } return null; };
function facts(f, set) {
  const p = amount(f, "203"), fat = amount(f, "204"), total = amount(f, "205", "205.2");
  // American carbohydrate counts the fibre; Australian labels do not. Take it out (209 starch and 269 sugars never go below).
  const fibre = amount(f, "291", "293"), c = total == null ? null : Math.max(0, total - (fibre || 0));
  const how = amount(f, "205") != null ? "" : total != null ? " (by summation)" : "";
  let kcal = amount(f, "208", "958", "957");
  if (kcal == null && p != null && fat != null && c != null) kcal = 4 * p + 4 * total + 9 * fat;
  const serves = (f.foodPortions || []).filter(s => s.gramWeight > 0).map(s => ({
    name: [s.amount != null ? String(s.amount) : "", s.modifier || s.portionDescription || (s.measureUnit && s.measureUnit.name !== "undetermined" ? s.measureUnit.name : "")].filter(Boolean).join(" ").trim(),
    g: Math.round(s.gramWeight * 10) / 10 })).filter(s => s.name).slice(0, 4);
  return { id: f.fdcId, set, name: f.description, kcal, p, c, fat, fibre, total, how, serves }; }
const round = (x, d = 1) => x == null ? null : Math.round(x * 10 ** d) / 10 ** d;

const sets = [["foundation", await load("foundation_food")], ["legacy", await load("sr_legacy_food")]];
const all = sets.flatMap(([set, s]) => s.foods.map(f => facts(f, set))).filter(f => f.kcal != null && f.p != null);
console.error(`${all.length} foods with energy and protein (${sets.map(([n, s]) => `${n} ${s.foods.length}`).join(", ")})`);

if (MODE === "find") {
  const lines = readFileSync("tools/food/staples.txt", "utf8").split("\n").filter(l => l.trim() && !l.startsWith("#"));
  for (const line of lines) {
    const [label, query] = line.split("|").map(s => s.trim());
    const words = query.toLowerCase().split(/\s+/);
    const scored = all.map(f => { const d = f.name.toLowerCase(); const hit = words.filter(w => d.includes(w)).length;
      return { f, score: hit / words.length - d.length / 2000 + (f.set === "foundation" ? 0.05 : 0) + (d === words[0] || d.startsWith(words[0] + ",") ? 0.1 : 0) - (/(babyfood|infant|restaurant|school|alaska native|usda commodity|rind only|honeydew)/i.test(d) ? 0.5 : 0) }; })
      .filter(x => x.score > 0.45).sort((a, b) => b.score - a.score).slice(0, 4);
    console.log(`\n# ${label}`);
    for (const { f } of scored) console.log(`  ${f.id} [${f.set}] ${f.name} | ${round(f.kcal, 0)} kcal, P ${round(f.p)}, C ${round(f.c)}${f.how} fibre ${round(f.fibre)}, F ${round(f.fat)} | ${f.serves.map(s => `${s.name}=${s.g}g`).join("; ")}`);
    if (!scored.length) console.log("  (nothing close)"); }
} else {
  const picks = JSON.parse(readFileSync("tools/food/picks.json", "utf8"));
  const byId = new Map(all.map(f => [f.id, f])); const out = [];
  for (const pick of picks.foods) { const f = byId.get(pick.id); if (!f) { console.error(`missing ${pick.id} ${pick.name}`); continue; }
    if (f.fibre == null && pick.fibreFrom) { const g = byId.get(pick.fibreFrom); console.error(`fibre for ${pick.name} (${f.name}) from ${g ? g.name : "MISSING"}: ${g && g.fibre}`);
      if (g && g.fibre != null) { f.fibre = g.fibre; f.c = Math.max(0, f.total - g.fibre); } }
    if (f.fibre == null && f.total > 1) console.error(`no fibre figure: ${pick.name} (${f.name}) carbs ${f.total}`);
    if (f.how) console.error(`carbs by summation: ${pick.name}`);
    out.push({ id: pick.key || f.id, name: pick.name, kcal: round(f.kcal, 0), p: round(f.p), c: round(f.c), f: round(f.fat), serves: pick.serves || f.serves, fibre: round(f.fibre), usda: f.name }); }
  console.log("FOODS-JSON-BEGIN"); console.log(JSON.stringify({ source: "USDA FoodData Central (public domain)", files: sets.map(([, s]) => s.url), foods: out })); console.log("FOODS-JSON-END"); }
