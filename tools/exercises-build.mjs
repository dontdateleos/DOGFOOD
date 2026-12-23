// Builds native/App/Resources/exercises.json from tools/exercises/new.txt (exercises the plan
// library lacks) and tools/exercises/cues.txt (how-to for lifts it has). Our own words, for
// logging and looking up: the planner never reads it. Fails on anything out of shape.
//   node tools/exercises-build.mjs          write the file
//   node tools/exercises-build.mjs --check  fail if the file is not what the sources make
import { readFileSync, writeFileSync } from "node:fs";
const root = new URL("..", import.meta.url).pathname;
const LIB = JSON.parse(readFileSync(root + "spec/libraries.json", "utf8")).libraries.EXERCISE_LIBRARY;
const AREAS = new Set(Object.keys(JSON.parse(readFileSync(root + "spec/constants.json", "utf8")).constants.BODY_AREAS));
const MOVES = new Set(["squat", "hinge", "push", "pull", "lunge", "carry", "core", "isolation"]);
const KIT = new Set(["barbell", "dumbbell", "kettlebell", "ez_bar", "trap_bar", "smith", "landmine", "cable", "machine", "band", "bodyweight", "bench", "box", "plate", "rings", "ball", "medicine_ball", "sled", "other"]);
const bad = [];
const rows = f => readFileSync(root + "tools/exercises/" + f, "utf8").split("\n").filter(l => l.trim() && !l.startsWith("#")).map(l => l.split("|").map(s => s.trim()));
const norm = s => s.toLowerCase().replace(/[\u2010-\u2015-]/g, " ").replace(/[\u2018\u2019'()\[\],.]/g, "").replace(/\s+/g, " ").trim();
const cues = (s, who) => { const c = s.split(";").map(x => x.trim()).filter(Boolean);
  if (c.length !== 3) bad.push(`${who}: ${c.length} cues`);
  for (const x of c) { if (!/\.$/.test(x)) bad.push(`${who}: "${x}" has no full stop`); if (x.length > 80) bad.push(`${who}: cue too long`); }
  return c; };
const mistake = (s, who) => { if (!s || !/\.$/.test(s)) bad.push(`${who}: mistake missing or no full stop`); return s; };
const known = new Map(); // every name the plan library answers to exactly
for (const [id, x] of Object.entries(LIB)) for (const a of [x.name, ...(x.aliases || [])]) known.set(norm(a), id);
const seen = new Map(), out = [];
for (const r of rows("new.txt")) {
  const [name, al, area, second, movement, kit, level, how, wrong] = r;
  if (r.length !== 9) { bad.push(`${name}: ${r.length} columns`); continue; }
  if (!AREAS.has(area)) bad.push(`${name}: area ${area}`);
  if (second && !AREAS.has(second)) bad.push(`${name}: second area ${second}`);
  if (second === area) bad.push(`${name}: same area twice`);
  if (!MOVES.has(movement)) bad.push(`${name}: movement ${movement}`);
  const equipment = kit.split(",").map(s => s.trim()); for (const k of equipment) if (!KIT.has(k)) bad.push(`${name}: equipment ${k}`);
  if (!["1", "2", "3"].includes(level)) bad.push(`${name}: level ${level}`);
  const aliases = al.split(",").map(s => s.trim()).filter(Boolean);
  for (const n of new Set([name, ...aliases].map(norm))) {
    if (known.has(n)) bad.push(`${name}: "${n}" is already the library's ${known.get(n)}`);
    if (seen.has(n)) bad.push(`${name}: "${n}" is already ${seen.get(n)}`); seen.set(n, name); }
  out.push({ name, aliases, area, secondaryArea: second, movement, equipment, level: +level, cues: cues(how, name), bad: mistake(wrong, name) }); }
const byId = {};
for (const r of rows("cues.txt")) { const [id, how, wrong] = r;
  if (r.length !== 3) bad.push(`${id}: ${r.length} columns`); if (!LIB[id]) bad.push(`${id}: not in the library`); if (byId[id]) bad.push(`${id}: twice`);
  byId[id] = { cues: cues(how, id), bad: mistake(wrong, id) }; }
if (bad.length) { console.error(bad.join("\n")); process.exit(1); }
const json = JSON.stringify({ exercises: out, cues: byId }) + "\n", path = root + "native/App/Resources/exercises.json";
if (process.argv.includes("--check")) { let now = ""; try { now = readFileSync(path, "utf8"); } catch {}
  if (now !== json) { console.error("exercises.json is out of date: node tools/exercises-build.mjs"); process.exit(1); } }
else writeFileSync(path, json);
console.log(`${out.length} exercises, how-to for ${Object.keys(byId).length} of the library's ${Object.keys(LIB).length}, ${json.length} bytes`);
