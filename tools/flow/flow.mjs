// The flow composer: builds a guided mobility session, step by step, from moves.txt and chains.txt.
// It is the reference the Swift engine is checked against. Same input, same session, every time.
// Rules and where they come from: docs/swift/FLOW.md.
import fs from 'node:fs';
const here = new URL('.', import.meta.url).pathname;

export const LEVEL = { stand: 3, wall: 3, hang: 3, squat: 2, lunge: 2, kneel: 2, fours: 1, dog: 1, prone: 0, sit: 0, back: 0, side: 0 };
// One natural step apart (cost 1). Standing to the floor in one go is the awkward one (3); the rest are 2.
const NEAR = {
  stand: ['squat', 'wall', 'hang', 'dog'], wall: ['stand'], hang: ['stand'], squat: ['stand', 'fours', 'sit', 'dog'],
  lunge: ['kneel', 'fours', 'dog'], kneel: ['fours', 'lunge', 'sit', 'dog', 'prone'], fours: ['kneel', 'dog', 'lunge', 'prone', 'sit', 'side', 'squat'],
  dog: ['fours', 'lunge', 'prone', 'stand', 'squat', 'kneel'], prone: ['fours', 'dog', 'kneel', 'side', 'back'],
  sit: ['back', 'fours', 'squat', 'side'], back: ['side', 'sit', 'prone'], side: ['back', 'sit', 'fours', 'prone'],
};
export function cost(a, b) {
  if (a === b) return 0;
  if (NEAR[a].includes(b) || NEAR[b].includes(a)) return 1;
  if ((LEVEL[a] === 3 && LEVEL[b] === 0) || (LEVEL[a] === 0 && LEVEL[b] === 3) || a === 'hang' || b === 'hang') return 3;
  return 2;
}
/// Seconds to get into the next move, by how big the change of position is.
export const READY = [3, 5, 8, 12], SWITCH = 4;

export const AREAS = ['ankles', 'calves', 'knees', 'hips', 'hams', 'adds', 'spine', 'shoulders', 'chest', 'scap', 'wrists', 'neck'];
export const FOCUS = {
  lower: { hips: 1, hams: 1, ankles: 0.7, adds: 0.7, calves: 0.5, knees: 0.5 },
  upper: { shoulders: 1, spine: 1, chest: 0.7, scap: 0.6, wrists: 0.4, neck: 0.4 },
  full: { hips: 1, hams: 0.8, spine: 1, shoulders: 0.8, ankles: 0.5, adds: 0.5, chest: 0.4, calves: 0.3, knees: 0.3, scap: 0.3, wrists: 0.2, neck: 0.2 },
};

/* The purposes. arc: the way the body travels (down = standing to the floor, floor = stays low, up = floor to standing,
   stand = never goes down). phases: share of the time. styles: the kinds of session it may be. */
export const SHAPES = {
  wake:     { arcs: ['up'], phases: { arrive: 0.07, open: 0.38, work: 0.45, close: 0.10 }, styles: ['flow', 'move', 'control'], cap: 25, ban: ['f'] },
  primer:   { arcs: ['up', 'stand'], phases: { open: 0.38, work: 0.52, close: 0.10 }, styles: ['move', 'control', 'flow'], cap: 20, noPassive: true },
  cooldown: { arcs: ['down'], phases: { arrive: 0.05, open: 0.12, work: 0.66, close: 0.17 }, styles: ['flow', 'hold'] },
  wind:     { arcs: ['floor'], phases: { arrive: 0.08, open: 0.10, work: 0.60, close: 0.12, rest: 0.10 }, styles: ['hold'], quiet: true },
  focus:    { arcs: ['down', 'floor'], phases: { arrive: 0.04, open: 0.18, work: 0.60, close: 0.11, rest: 0.07 }, styles: ['flow', 'hold', 'control', 'move'] },
  recover:  { arcs: ['down', 'floor'], phases: { arrive: 0.04, open: 0.18, work: 0.60, close: 0.11, rest: 0.07 }, styles: ['flow', 'hold', 'move'] },
  reset:    { arcs: ['stand'], phases: { open: 0.33, work: 0.55, close: 0.12 }, styles: ['flow', 'control'], cap: 30 },
};
const STATIONS = {
  down:  { arrive: [3], open: [3, 2], work: [2, 1, 0], close: [0], rest: [0] },
  floor: { arrive: [0], open: [0, 1], work: [1, 2, 0], close: [0], rest: [0] },
  up:    { arrive: [0], open: [0, 1], work: [1, 2, 3], close: [3], rest: [3] },
  stand: { arrive: [3], open: [3], work: [3, 2], close: [3], rest: [3] },
};
const REVERSALS = { down: 1, floor: 0, up: 1, stand: 0 };
/// On your feet or on the ground (a squat is neither): for counting how often a session sends you up and down.
export const HEIGHT = { stand: 1, wall: 1, hang: 1, squat: null, lunge: 0, kneel: 0, fours: 0, dog: 0, prone: 0, sit: 0, back: 0, side: 0 };
/// How much each kind of session wants each method in its main part.
const STYLE = {
  flow:    { w: { M: 1, P: 1, A: 0.6, C: 0.7, X: 0.2, L: 0.3 }, hold: 0.8, chain: 1.6 },
  hold:    { w: { P: 1.6, M: 0.25, X: 0.4, A: 0.15, C: 0.1, L: 0.05 }, hold: 1.6, chain: 1.3 },
  control: { w: { P: 0.8, X: 1.5, A: 1.5, L: 1.1, C: 1, M: 0.5 }, hold: 1, chain: 1.5 },
  move:    { w: { M: 1.3, C: 1.6, L: 1.1, A: 0.8, P: 0.3, X: 0.1 }, hold: 0.7, chain: 1.6 },
};
/// What the planner's rung for an area asks for.
const RUNG = { access: { P: 1.3, M: 1.2, X: 1.2, max: 2 }, control: { A: 1.5, C: 1.3, P: 0.8, max: 3 }, load: { L: 1.7, A: 1.2, C: 1.2, P: 0.7, max: 3 } };

// ---- the library ----
function parseDose(s) {
  const m = /^([hrtb])(\d+)(?:\/(\d+))?(?::(\d+)-(\d+))?$/.exec(s);
  if (!m) throw new Error('dose ' + s);
  const k = m[1], n = +m[2];
  if (k === 'r') { const per = +(m[3] || 4); return { kind: 'r', reps: n, per, secs: n * per, min: n * per, max: n * per }; }
  const lo = m[4] ? +m[4] : Math.max(10, Math.round(n * 0.5)), hi = m[5] ? +m[5] : Math.min(240, n * 2);
  return { kind: k, secs: n, min: lo, max: hi };
}
const rows = f => fs.readFileSync(here + f, 'utf8').split('\n').filter(l => l.trim() && !l.startsWith('#')).map(l => l.split('|').map(x => x.trim()));
function loadCues() {
  try { return JSON.parse(fs.readFileSync(here + '../../spec/libraries.json', 'utf8')).libraries.MOBILITY_CUES; } catch { return {}; }
}
export function library() {
  const cues = loadCues(), moves = {}, bases = s => s.split(',').flatMap(x => x === 'up' ? ['stand', 'sit', 'kneel'] : [x]);
  for (const [id, name, base, areas, dose, method, family, sides, needs, flags, level, cue] of rows('moves.txt')) {
    const [from, to] = base.split('>');
    const a = Object.fromEntries(areas.split(',').map(x => { const [k, v] = x.split(':'); return [k, +v]; }));
    for (const k in a) if (!AREAS.includes(k)) throw new Error(id + ': area ' + k);
    for (const b of [...bases(from), ...(to ? [to] : [])]) if (!(b in LEVEL)) throw new Error(id + ': base ' + b);
    if (moves[id]) throw new Error('twice: ' + id);
    moves[id] = { id, name, bases: bases(from), exit: to || null, areas: a, dose: parseDose(dose), method, family, sides: sides === '2' ? 2 : sides === 'alt' ? 'alt' : 1,
      needs: needs === '-' ? null : needs, flags: new Set(flags === '-' ? [] : flags.split(',')), level: +level, cue: cue || cues[name] || '' };
    if (!moves[id].cue) throw new Error('no cue: ' + id);
  }
  const chains = rows('chains.txt').map(([id, name, phase, styles, sides, list, from]) => ({
    id, name, phase, styles: styles.split(','), sides: +sides, from,
    moves: list.split(',').map(x => { const [mid, d] = x.trim().split('='); if (!moves[mid]) throw new Error(id + ': no move ' + mid); return { m: moves[mid], dose: d ? parseDose(d) : moves[mid].dose }; }),
  }));
  return { moves, chains };
}

const WHY = [];
// ---- seeded chance ----
function hash(str) { let h = 1779033703 ^ str.length; for (let i = 0; i < str.length; i++) { h = Math.imul(h ^ str.charCodeAt(i), 3432918353); h = (h << 13) | (h >>> 19); } h = Math.imul(h ^ (h >>> 16), 2246822507); h = Math.imul(h ^ (h >>> 13), 3266489909); return (h ^ (h >>> 16)) >>> 0; }
function rng(seed) { let a = hash(seed); return () => { a |= 0; a = (a + 0x6D2B79F5) | 0; let t = Math.imul(a ^ (a >>> 15), 1 | a); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; }; }

// ---- blocks: a chain, or one move on its own ----
const NEUTRAL = m => m.flags.has('c') || m.flags.has('hub') || m.method === 'R';
function makeBlock(id, name, phase, items, sides, chain) {
  let time = 0, w = 0; const areaSecs = {}, methods = {}, fam = new Set(), flags = new Set();
  for (const { m, dose } of items) {
    const per = sides === 2 ? 2 : (m.sides === 2 ? 2 : 1), t = dose.secs * per;
    time += t + 4 * per;
    for (const k in m.areas) areaSecs[k] = (areaSecs[k] || 0) + t * m.areas[k];
    methods[m.method] = (methods[m.method] || 0) + t;
    if (!NEUTRAL(m)) fam.add(m.family);
    for (const f of m.flags) flags.add(f);
    if (m.flags.has('w')) w += t;
  }
  return { id, name, phase, items, sides, chain, time, areaSecs, methods, fam, flags, w, level: Math.max(...items[0].m.bases.map(b => LEVEL[b])), levels: new Set(items[0].m.bases.map(b => LEVEL[b])) };
}

/* The session.
   o: { date 'YYYY-MM-DD', slot, minutes, shape, style?, arc?, focus 'lower'|'upper'|'full' or areas {area: weight}, rung {area: access|control|load},
        gear ['wall','band',…], avoid ['w','k',…], history [{ date, focus, style, arc, moves: [ids] }] newest first, block 'YYYY-MM-DD' (start of the 4 weeks), again n } */
export function compose(o, lib = library()) {
  const shape = SHAPES[o.shape], areas = o.areas || FOCUS[o.focus || 'full'], focusKey = o.focus || Object.keys(areas).sort().join('+');
  const past = (o.history || []).filter(h => h.focus === focusKey && h.shape === o.shape);
  const base = [o.date, o.slot || '', o.shape, focusKey, o.minutes, o.again || 0].join('|');
  // The kind of session and the way it travels: whichever this focus has gone longest without.
  const rungs = Object.keys(areas).map(a => (o.rung || {})[a] || 'access');
  const fits = s => s === 'hold' ? !rungs.every(r => r === 'load') : s === 'move' ? true : true;
  const turn = (list, key) => { const r = rng(base + key); const seen = k => { const i = past.findIndex(h => h[key] === k); return i < 0 ? 99 : i; };
    return [...list].map(k => [k, seen(k) + r() * 0.5]).sort((a, b) => b[1] - a[1])[0][0]; };
  const style = o.style || turn(shape.styles.filter(fits), 'style'), arc = o.arc || turn(shape.arcs, 'arc');
  let best = null; WHY.length = 0;
  for (let i = 0; i < 16; i++) {
    const s = build(o, lib, shape, areas, focusKey, past, style, arc, base + '#' + i);
    if (s && (!best || s.score > best.score)) best = s;
  }
  if (!best) throw new Error('no session for ' + base + ' (' + [...new Set(WHY)].join(', ') + ')');
  return best;
}

function build(o, lib, shape, areas, focusKey, past, style, arc, seed) {
  const r = rng(seed), total = o.minutes * 60, gear = new Set(o.gear || []), avoid = new Set([...(o.avoid || []), ...(shape.ban || [])]);
  const st = STATIONS[arc], S = STYLE[style], rung = a => RUNG[(o.rung || {})[a] || 'access'];
  const maxLevel = Math.max(...Object.keys(areas).map(a => rung(a).max));
  // A standing session never leaves its feet; a floor session never gets up.
  const baseOk = b => arc === 'stand' ? LEVEL[b] === 3 && b !== 'hang' || b === 'squat' : arc === 'floor' ? HEIGHT[b] !== 1 : true;
  const ok = m => (!m.needs || gear.has(m.needs)) && ![...m.flags].some(f => avoid.has(f)) && m.level <= maxLevel && m.bases.some(baseOk)
    && (!shape.quiet || m.flags.has('q') || NEUTRAL(m)) && !(shape.noPassive && m.method === 'P' && m.dose.min > 20) && !(o.shape === 'wake' && m.method === 'P' && m.dose.min > 25);
  // How fresh a move is: one from the last session of this kind is worth a third, then it climbs back.
  const fresh = id => { const i = past.findIndex(h => h.moves.includes(id)); return i < 0 ? 1 : [0.3, 0.55, 0.8][i] ?? 1; };

  const blocksFor = phase => {
    const out = [];
    for (const c of lib.chains) if (c.phase === phase && c.styles.includes(style) && c.moves.every(x => ok(x.m))) { const b = makeBlock(c.id, c.name, phase, c.moves, c.sides, true); b.only = c.styles.length <= 2; out.push(b); }
    if (phase === 'open') for (const c of lib.chains) if (c.phase === 'open' && c.styles.includes(style)) for (let n = c.moves.length - 1; n >= 2; n--) {
      const part = c.moves.slice(0, n); if (part.every(x => ok(x.m))) { const b = makeBlock(c.id, c.name, phase, part, c.sides, true); b.part = true; out.push(b); } }
    if (phase === 'work') for (const m of Object.values(lib.moves)) if (ok(m) && !NEUTRAL(m)) out.push(makeBlock(m.id, m.name, phase, [{ m, dose: m.dose }], 1, false));
    const apt = b => { let on = 0, all = 0; for (const a in b.areaSecs) { all += b.areaSecs[a]; if (areas[a]) on += b.areaSecs[a]; } return on / all; };
    const ends = b => { const x = b.items[b.items.length - 1].m; return x.exit || x.bases[0]; };
    return out.filter(b => st[phase].some(l => b.levels.has(l)) && (phase !== 'work' || apt(b) >= 0.55) && !((arc === 'down' || arc === 'floor') && phase === 'work' && HEIGHT[ends(b)] === 1 && !b.levels.has(3)));
  };
  const share = p => (shape.phases[p] || 0) * total * 0.9;   // a tenth of the time goes on getting into position
  const picked = { arrive: [], open: [], work: [], close: [], rest: [] }, usedMoves = new Set(), usedFam = new Set();
  const take = b => { picked[b.phase].push(b); for (const x of b.items) if (!NEUTRAL(x.m)) usedMoves.add(x.m.id); for (const f of b.fam) usedFam.add(f); };

  // What each area is owed, in seconds.
  const sum = Object.values(areas).reduce((a, b) => a + b, 0), need = {}, had = {};
  const big = Math.max(...Object.values(areas));
  for (const a in areas) need[a] = Math.min(240, areas[a] / sum * (share('work') + share('open') * 0.5)) * (areas[a] <= big * 0.4 ? 0.6 : 1);
  const gain = b => { let g = 0; for (const a in b.areaSecs) if (need[a]) g += Math.min(Math.max(0, need[a] - (had[a] || 0)), b.areaSecs[a]); return g; };
  const still = {}, stillOf = b => { const o = {}; for (const { m, dose } of b.items) if (m.method === 'P' || m.method === 'X') for (const a in m.areas) o[a] = (o[a] || 0) + dose.secs * (b.sides === 2 || m.sides === 2 ? 2 : 1) * S.hold * m.areas[a]; return o; };
  const roomFor = b => { const o = stillOf(b); return Object.keys(o).every(a => (still[a] || 0) + o[a] <= 250); };
  const count = b => { for (const a in b.areaSecs) had[a] = (had[a] || 0) + b.areaSecs[a]; const o = stillOf(b); for (const a in o) still[a] = (still[a] || 0) + o[a]; };
  const inPlay = b => picked.work.some(x => x.items.some(i => i.m.bases.some(v => b.items[0].m.bases.includes(v)))) ? 1.4 : 1;
  const methodFit = (b, phase) => { let t = 0, f = 0; for (const { m, dose } of b.items) { const top = Object.entries(m.areas).filter(([a]) => areas[a]).sort((x, y) => y[1] - x[1])[0];
      const rw = top ? (rung(top[0])[m.method] || 1) : 1; f += dose.secs * (phase === 'open' ? ({ M: 1, C: 1, A: 0.6, R: 0.6, P: 0.5 }[m.method] || 0.3) : (S.w[m.method] ?? 0.5) * rw); t += dose.secs; } return f / t; };
  const novelty = b => b.items.reduce((a, x) => a * (NEUTRAL(x.m) ? 1 : fresh(x.m.id)), 1) ** (1 / b.items.length);
  const free = b => b.items.every(x => NEUTRAL(x.m) || !usedMoves.has(x.m.id)) && ![...b.fam].some(f => usedFam.has(f));
  // Never the same chain two sessions running.
  const again = b => b.chain && !!past[0] && b.items.filter(x => !NEUTRAL(x.m)).every(x => past[0].moves.includes(x.m.id));
  const draw = scored => { const top = scored.sort((a, b) => b[1] - a[1]).slice(0, 3), t = top.reduce((a, x) => a + x[1], 0); let k = r() * t; for (const x of top) { k -= x[1]; if (k <= 0) return x[0]; } return top[0][0]; };

  if (shape.phases.close) {
    const want = st.close[0] === 3 ? (shape.cap ? 'closing-ready' : 'closing-up') : style === 'hold' ? 'closing-long' : share('close') < 75 ? 'closing-short' : 'closing';
    const c = lib.chains.find(x => x.id === want); const b = makeBlock(c.id, c.name, 'close', c.moves, 1, true); picked.close.push(b); for (const x of b.items) if (!NEUTRAL(x.m)) usedMoves.add(x.m.id);
  }
  // The anchor: one deep hold for the lead area, the same one for the whole four weeks, so progress shows.
  const lead = Object.entries(areas).reduce((a, b) => b[1] > a[1] ? b : a)[0];
  const work = blocksFor('work');
  let anchor = null;
  if (share('work') > 150 && !shape.noPassive && o.shape !== 'wake') {
    const cands = Object.values(lib.moves).filter(m => ok(m) && m.flags.has('pk') && (m.areas[lead] || 0) >= 0.75 && m.bases.some(b => st.work.includes(LEVEL[b]))).sort((a, b) => a.id.localeCompare(b.id));
    if (cands.length) {
      const blockNo = Math.floor(Date.parse((o.block || o.date) + 'T00:00:00Z') / 864e5 / 28);
      anchor = cands[(hash('anchor|' + lead) + blockNo) % cands.length];
      const homes = work.filter(b => b.chain && b.items.some(x => x.m === anchor) && b.time <= share('work') * 0.6);
      const b = homes.length ? homes[Math.floor(r() * homes.length)] : makeBlock(anchor.id, anchor.name, 'work', [{ m: anchor, dose: anchor.dose }], 1, false);
      b.anchor = true; take(b); count(b);
    }
  }
  // The main part: whatever best pays down what the areas are owed, for the time it takes.
  let left = share('work') - picked.work.reduce((a, b) => a + b.time, 0), fill = false;
  for (let guard = 0; guard < 40 && left > 25; guard++) {
    const scored = [];
    // Chains first; single moves only once no chain fits, to pay what is still owed.
    for (const b of work) { if (b.time > left + 20 || !free(b) || (!fill && !b.chain) || !roomFor(b) || again(b)) continue; const g = gain(b); if (g <= 0) continue;
      const top = st.work[st.work.length - 1], rise = arc === 'up' && b.levels.has(top) && !picked.work.some(x => x.levels.has(top)) ? 1.8 : 1;
      scored.push([b, g / b.time * methodFit(b, 'work') * novelty(b) * (b.chain ? S.chain * (b.only ? 1.3 : 1) : inPlay(b)) * rise * (0.85 + r() * 0.3)]); }
    if (!scored.length) { if (fill) break; fill = true;
      if (picked.work.reduce((a, b) => a + b.w, 0) > 75 && !avoid.has('w') && !avoid.has('k')) { const c = lib.chains.find(x => x.id === 'wrist-prep'); count(makeBlock(c.id, c.name, 'open', c.moves, 1, true)); for (const x of c.moves) usedMoves.add(x.m.id); }
      continue; }
    const b = draw(scored); take(b); count(b); left -= b.time;
  }
  // The warm-up: moving, and pointed at the same areas.
  left = share('open');
  const opens = blocksFor('open'), GENERAL = { spine: 0.3, hips: 0.3, shoulders: 0.1 };
  const warm = b => { let g = 0; for (const a in b.areaSecs) g += b.areaSecs[a] * ((areas[a] || 0) / sum * 3 + (GENERAL[a] || 0)); return g / b.time; };
  for (let guard = 0; guard < 4 && left > 30; guard++) {
    const can = opens.filter(b => !picked.open.some(x => x.id === b.id || x.items.some(i => b.items.some(j => j.m === i.m))) && b.time <= left + 25 && free(b)), bestWarm = Math.max(0, ...can.map(warm));
    // A warm-up has to be about today's areas: nothing under half as apt as the best on offer.
    const scored = can.filter(b => warm(b) >= bestWarm * 0.5 && warm(b) > 0.12).map(b => [b, warm(b) * methodFit(b, 'open') * novelty(b) * (b.part ? 0.6 : 1) * (0.85 + r() * 0.3)]);
    if (!scored.length) break;
    const b = draw(scored); take(b); count(b); left -= b.time;
  }
  // Weight on the hands later means wrists first.
  let wristBlock = null;
  const hands = picked.work.reduce((a, b) => a + b.w, 0);
  const wrist = lib.chains.find(c => c.id === 'wrist-prep');
  if (hands > 75 && !avoid.has('w') && !avoid.has('k') && st.open.concat(st.work).includes(1) && !picked.open.some(b => b.id === 'wrist-prep')) {
    wristBlock = makeBlock(wrist.id, wrist.name, 'open', wrist.moves, 1, true);
  }
  const one = (id, phase, secs) => { const m = lib.moves[id]; return makeBlock(id, m.name, phase, [{ m, dose: { ...m.dose, secs: Math.min(m.dose.max, Math.max(m.dose.min, secs)) } }], 1, false); };
  if (shape.phases.arrive) picked.arrive.push(one(st.arrive[0] === 3 ? 'standing-tall-breath' : ['slow-breathing-on-your-back', 'slow-breathing-on-your-back', 'seated-slow-breathing'][Math.floor(r() * 3)], 'arrive', share('arrive')));
  if (shape.phases.rest) picked.rest.push(one(gear.has('wall') && r() < 0.4 ? 'legs-up-the-wall' : 'lie-still', 'rest', share('rest')));

  // Order: phases in turn; inside one, by the stations of the arc, then by the smallest change of position.
  const lead0 = (Math.floor(Date.parse(o.date + 'T00:00:00Z') / 864e5) + (o.again || 0)) % 2 ? 'L' : 'R', other = lead0 === 'L' ? 'R' : 'L';
  const steps = []; let at = null;
  const reach = (m) => { const bs = m.bases.filter(baseOk); return at ? Math.min(...bs.map(x => cost(at, x))) : 0; };
  const baseFor = m => { const bs = m.bases.filter(baseOk); if (!at) return bs[0];
    return bs.slice().sort((a, b) => cost(at, a) - cost(at, b) || Math.abs(LEVEL[at] - LEVEL[a]) - Math.abs(LEVEL[at] - LEVEL[b]) || (a === 'kneel' ? -1 : b === 'kneel' ? 1 : 0))[0]; };
  const emit = (b, m, dose, side, phase) => { const from = baseFor(m); steps.push({ id: m.id, name: m.name, side, base: from, exit: m.exit || from, dose, m, phase, block: b.id, blockName: b.chain ? b.name : null, two: b.sides === 2, anchor: !!(b.anchor && m === anchor) }); at = m.exit || from; };
  const out = b => { const x = b.items[b.items.length - 1].m; return x.exit || (x.bases.length === 1 ? x.bases[0] : null); };
  // First the order of the blocks, then the wrist prep in front of the first one that loads the hands, then the steps.
  const seq = [];
  for (const phase of ['arrive', 'open', 'work', 'close', 'rest']) {
    const pool = picked[phase].slice(), order = st[phase];
    const station = b => { const i = order.findIndex(l => b.levels.has(l)); return i < 0 ? 9 : i; };
    // On the floor: face down, then side, then sitting, then on your back, so the main part ends where the close begins.
    const FR = { prone: 0, side: 1, sit: 2, back: 3 }, floorRank = b => { const e = b.items[0].m.bases[0], x = out(b) || e; return e in FR ? FR[e] * 10 + (FR[x] ?? FR[e]) : -1; };
    const leaves = b => { const e = out(b); return e && !b.levels.has(LEVEL[e]) ? 1 : 0; };
    const depth = b => { const t = Object.values(b.methods).reduce((a, x) => a + x, 0), still = ((b.methods.P || 0) + (b.methods.X || 0)) / t; return b.anchor ? 3 : still > 0.7 ? 2 : still > 0.3 ? 1 : 0; };
    while (pool.length) {
      pool.sort((a, b) => station(a) - station(b) || (phase === 'open' ? (a.w > 20 ? 1 : 0) - (b.w > 20 ? 1 : 0) : 0) || floorRank(a) - floorRank(b) || leaves(a) - leaves(b) || depth(a) - depth(b) || reach(a.items[0].m) - reach(b.items[0].m) || (a.anchor ? 1 : 0) - (b.anchor ? 1 : 0) || a.id.localeCompare(b.id));
      const b = pool.shift(); seq.push([b, phase]); at = out(b) || baseFor(b.items[0].m);
    }
  }
  if (wristBlock) { const i = seq.findIndex(([b]) => b.w > 60 || b.w > b.time * 0.5);
    const before = seq.slice(0, Math.max(0, i)).reduce((a, [b]) => a + (b.areaSecs.wrists || 0), 0);
    if (i >= 0 && before < 40) { const high = seq[i][0].levels.has(3), c = lib.chains.find(x => x.id === (high ? 'wrist-prep-up' : 'wrist-prep')); const taken = new Set(seq.flatMap(([b]) => b.chain ? b.items.map(x => x.m.id) : [])), list = c.moves.filter(x => !taken.has(x.m.id)), ids = new Set(list.map(x => x.m.id));
      if (list.length) seq.splice(i, 0, [makeBlock(c.id, c.name, 'open', list, 1, true), seq[i][1]]);
      for (let k = seq.length - 1; k >= 0; k--) if (!seq[k][0].chain && ids.has(seq[k][0].id)) seq.splice(k, 1); } }
  at = null;
  for (const [b, phase] of seq) {
    if (b.sides === 2) for (const side of [lead0, other]) for (const { m, dose } of b.items) emit(b, m, dose, m.sides === 2 ? side : null, phase);
    else for (const { m, dose } of b.items) { if (m.sides === 2) { emit(b, m, dose, lead0, phase); emit(b, m, dose, other, phase); } else emit(b, m, dose, null, phase); }
  }

  // A neutral move after a long hip hold or a run of backbends.
  const N = { fours: 'tabletop-hip-circles', back: 'windshield-wipers', prone: 'prone-wipers', sit: 'seated-cat-cow', kneel: 'childs-pose', lunge: 'tabletop-hip-circles', dog: 'dog-pedal' };
  for (let i = 0; i < steps.length; i++) {
    const s = steps[i], nx = steps[i + 1], lastSide = !nx || nx.id !== s.id;
    if (!lastSide || !nx || NEUTRAL(nx.m) || nx.phase !== 'work' && nx.phase !== 'close') continue;
    const long = s.m.flags.has('n') && s.dose.secs * S.hold >= 55, bend = s.m.flags.has('e') && !nx.m.flags.has('e');
    const id = bend ? (N[s.exit] === 'prone-wipers' ? 'childs-pose' : null) : long ? N[s.exit] : null;
    if (!id || !lib.moves[id] || [...lib.moves[id].flags].some(f => avoid.has(f) && f !== 'q')) continue;
    const m = lib.moves[id], b = m.bases.includes(s.exit) ? s.exit : m.bases[0];
    steps.splice(i + 1, 0, { id, name: m.name, side: null, base: b, exit: b, dose: { ...m.dose, secs: Math.min(m.dose.secs, 20), reps: m.dose.reps ? Math.min(m.dose.reps, 6) : undefined }, m, phase: s.phase, block: s.block, blockName: s.blockName, counter: true });
  }

  // Hands off the floor: after about two and a half minutes of weight on the hands, shake them out before the next move.
  if (!avoid.has('q')) { let run = 0;
    for (let i = 0; i < steps.length; i++) { const s = steps[i], nx = steps[i + 1];
      run = s.m.flags.has('w') ? run + s.dose.secs + 5 : 0;
      if (run > 170 && nx && nx.m.flags.has('w') && (nx.block !== s.block || (!s.two && nx.id !== s.id))) { const m = lib.moves['fist-rolls'], b = ['kneel', 'sit', 'stand'].sort((x, y) => cost(s.exit, x) + cost(x, nx.base) - cost(s.exit, y) - cost(y, nx.base))[0];
        steps.splice(i + 1, 0, { id: m.id, name: m.name, side: null, base: b, exit: b, dose: { ...m.dose, reps: 6, secs: 24 }, m, phase: s.phase, block: s.block, blockName: s.blockName, counter: true }); run = 0; } } }

  // Seconds: the style's hold length, then stretch or shrink the holds to land on the clock.
  const cap = shape.cap || 999;
  for (const s of steps) {
    const d = s.dose, reps = d.kind === 'r'; s.flex = true;
    s.lo = reps ? Math.max(2, Math.ceil(d.reps * 0.6)) * d.per : Math.min(cap, d.min ?? s.m.dose.min); s.hi = reps ? Math.ceil(d.reps * 1.5) * d.per : Math.min(cap, Math.max(s.lo, d.max ?? s.m.dose.max));
    const k = s.m.method === 'R' || NEUTRAL(s.m) ? 1 : S.hold * (shape.quiet ? 1.2 : 1) * (s.anchor ? 1.25 : 1);
    s.secs = reps ? d.secs : Math.round(Math.min(s.hi, Math.max(s.lo, d.secs * k)));
  }
  steps.forEach((s, i) => { const p = steps[i - 1]; s.ready = !p ? 5 : p.id === s.id && p.side !== s.side ? SWITCH : READY[cost(p.exit, s.base)]; });
  const length = () => steps.reduce((a, s) => a + s.secs + s.ready, 0);
  for (let pass = 0; pass < 6; pass++) {
    const off = total - length(); if (Math.abs(off) <= 6) break;
    const flex = steps.filter(s => s.flex && (off > 0 ? s.secs < s.hi : s.secs > s.lo)); if (!flex.length) break;
    const room = flex.reduce((a, s) => a + (off > 0 ? s.hi - s.secs : s.secs - s.lo), 0), f = Math.min(1, Math.abs(off) / room);
    for (const s of flex) s.secs = Math.round(s.secs + Math.sign(off) * f * (off > 0 ? s.hi - s.secs : s.secs - s.lo));
    for (const s of steps) if (s.flex && s.side) { const tw = steps.find(x => x !== s && x.id === s.id && x.block === s.block && x.side && x.side !== s.side); if (tw) tw.secs = s.secs; }
  }
  for (const s of steps) if (s.dose.kind === 'r') { s.reps = Math.max(2, Math.round(s.secs / s.dose.per)); s.secs = s.reps * s.dose.per; }
  for (const s of steps) if (s.side) { const tw = steps.find(x => x !== s && x.id === s.id && x.block === s.block && x.side && x.side !== s.side); if (tw) { tw.secs = s.secs; tw.reps = s.reps; } }

  // The checks. A session that fails one is thrown away and another is tried.
  const len = length(), fail = why => { WHY.push(why + ' ' + Math.round(len) + '/' + total); if (process.env.FLOW_DEBUG) console.error('  thrown away:', why, Math.round(len), steps.length); return null; };
  if (Math.abs(len - total) > Math.max(25, total * 0.04)) return fail('length');
  let run = 0; for (const s of steps) { run = s.m.flags.has('w') ? run + s.secs + s.ready : 0; if (run > 300) return fail('hands'); }
  const lv = steps.map(s => HEIGHT[s.base]).filter(l => l !== null).filter((l, i, a) => i === 0 || l !== a[i - 1]), rev = lv.length - 1;
  if (rev > REVERSALS[arc]) return fail('up and down');
  const per = {}; for (const s of steps) if (s.m.method === 'P' || s.m.method === 'X') for (const a in s.m.areas) per[a] = (per[a] || 0) + s.secs * s.m.areas[a];
  const over = Object.values(per).reduce((a, v) => a + Math.max(0, v - 300), 0);
  const sides = {}; for (const s of steps) if (s.side) sides[s.block + s.id] = (sides[s.block + s.id] || 0) + (s.side === 'L' ? s.secs : -s.secs);
  if (Object.values(sides).some(v => v !== 0)) return fail('sides');
  const got = {}; for (const s of steps) for (const a in s.m.areas) got[a] = (got[a] || 0) + s.secs * (s.side ? 1 : s.m.sides === 2 ? 1 : 1) * s.m.areas[a];
  const cover = Object.keys(areas).reduce((a, k) => a + Math.min(1, (got[k] || 0) / Math.max(1, need[k])) * areas[k], 0) / sum;
  const travel = steps.reduce((a, s, i) => a + (i ? cost(steps[i - 1].exit, s.base) : 0), 0);
  const kinds = new Set(steps.filter(s => !NEUTRAL(s.m)).map(s => s.id));
  return { date: o.date, shape: o.shape, focus: focusKey, style, arc, minutes: o.minutes, seconds: len, lead, anchor: anchor ? anchor.id : null,
    steps: steps.map(s => ({ id: s.id, name: s.name, side: s.side, base: s.base, secs: s.secs, reps: s.reps || null, per: s.dose.per || null, ready: s.ready, phase: s.phase, chain: s.blockName, cue: s.m.cue, method: s.m.method, anchor: s.anchor || false })),
    moves: [...kinds], workMoves: [...new Set(steps.filter(s => s.phase === 'work' && !s.anchor && !s.counter && !NEUTRAL(s.m) && s.block.indexOf('wrist-prep') < 0).map(s => s.id))], cover, travel, reversals: rev, areaSeconds: got, score: cover * 2 - travel / steps.length * 0.6 - over / 600 + kinds.size * 0.004 };
}

/// A session as lines of text.
export function show(s) {
  const mmss = t => Math.floor(t / 60) + ':' + String(Math.round(t % 60)).padStart(2, '0'); let t = 0, phase = '', out = [`${s.shape} · ${s.focus} · ${s.style} · ${s.arc} · ${mmss(s.seconds)} · ${s.steps.length} steps · travel ${s.travel} · turns ${s.reversals}`];
  for (const x of s.steps) { if (x.phase !== phase) { phase = x.phase; out.push('  ' + phase.toUpperCase()); } t += x.ready;
    out.push(`   ${mmss(t).padStart(5)}  ${x.base.padEnd(6)} ${(x.name + (x.side ? ' · ' + (x.side === 'L' ? 'left' : 'right') : '')).padEnd(44)} ${(x.reps ? x.reps + ' reps' : x.secs + ' s').padEnd(8)} ${x.anchor ? '◆ ' : ''}${x.chain || ''}`); t += x.secs; }
  return out.join('\n');
}

if (process.argv[1] && process.argv[1].endsWith('flow.mjs')) {
  const [shape = 'focus', focus = 'lower', minutes = '20', date = '2027-01-04', style] = process.argv.slice(2);
  console.log(show(compose({ date, shape, focus, minutes: +minutes, style, gear: ['wall'] })));
}
