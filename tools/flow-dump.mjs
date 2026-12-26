/* FLOW DUMP — the flow library and the composer's answers, for the Swift port
   (native/Engine/Sources/AppCore/Flow/Flow.swift, checked by FlowTests.swift).

   spec/flow.json          the library only (it ships inside the app, so it stays small):
     moves    every move of tools/flow/moves.txt as library() returns it, in the order the composer walks
              them (an array, because a JSON object does not keep its order everywhere). `areas` is a list of
              [area, share] pairs in the file's order, `flags` a list in the order the Set iterates,
              `dose` the parsed dose, `cue` already filled in.
     chains   every chain of chains.txt in file order; each of its moves is { m: move id, dose }.

   spec/flow-answers.json  what compose() gives, for the tests:
     strings  every piece of text the answers use, once. Steps and move lists point into it by number.
     fields   the order of a step's fields. A step is a list in that order: id, name, side, base, phase,
              chain, cue and method are numbers into `strings` (null stays null); secs, reps, per and ready
              are the numbers themselves; anchor is 1 or 0.
     answers  { input, session }. `input` is what compose was given, except `areas`, a list of
              [area, weight] pairs in key order, and the `moves` of each history entry, numbers into
              `strings`. `session` is null where compose threw, with `threw` holding the message.

   Run:  node tools/flow-dump.mjs      (the same bytes every time) */
import fs from 'node:fs';
import { compose, library, SHAPES } from './flow/flow.mjs';

const root = new URL('..', import.meta.url).pathname;
const lib = library();

// ---- the library ----
// The composer sorts ids with localeCompare; the Swift port compares them unit by unit. Make sure they agree.
const plain = (a, b) => a < b ? -1 : a > b ? 1 : 0;
const allIds = [...Object.keys(lib.moves), ...lib.chains.map(c => c.id)];
if (JSON.stringify([...allIds].sort((a, b) => a.localeCompare(b))) !== JSON.stringify([...allIds].sort(plain))) throw new Error('an id sorts differently by localeCompare: keep ids to a-z, 0-9 and -');
for (const id of allIds) if (!/^[a-z0-9-]+$/.test(id)) throw new Error('id ' + id);

const libraryOut = {
  moves: Object.values(lib.moves).map(m => ({ id: m.id, name: m.name, bases: m.bases, exit: m.exit, areas: Object.entries(m.areas), dose: m.dose,
    method: m.method, family: m.family, sides: m.sides, needs: m.needs, flags: [...m.flags], level: m.level, cue: m.cue })),
  chains: lib.chains.map(c => ({ id: c.id, name: c.name, phase: c.phase, styles: c.styles, sides: c.sides, from: c.from, moves: c.moves.map(x => ({ m: x.m.id, dose: x.dose })) })),
};
const one = x => JSON.stringify(x);
const libText = '{\n"moves": [\n' + libraryOut.moves.map(one).join(',\n') + '\n],\n"chains": [\n' + libraryOut.chains.map(one).join(',\n') + '\n]\n}\n';

// ---- the cases ----
const day = i => new Date(Date.UTC(2027, 0, 4) + i * 864e5).toISOString().slice(0, 10);
const inputs = [];
const add = o => inputs.push(o);

// The matrix of flow-test.mjs: every shape and length, each focus and kit, two of its six dates.
const cases = [['focus', [15, 20, 30]], ['recover', [20, 30, 40]], ['cooldown', [8, 12]], ['wind', [15, 20, 30]], ['wake', [8, 10, 12]], ['primer', [6, 8, 10]], ['reset', [3, 5]]];
if (cases.map(c => c[0]).sort().join() !== Object.keys(SHAPES).sort().join()) throw new Error('a shape is missing from the matrix');
const kits = [[], ['wall'], ['wall', 'band', 'bar']];
let c = 0;
for (const [shape, mins] of cases) for (const minutes of mins) for (const focus of ['lower', 'upper', 'full']) for (const gear of kits) {
  for (const d of [c % 6, (c + 3) % 6]) add({ date: day(d * 3), shape, focus, minutes, gear });
  c++;
}

// Areas with weights of their own, in place of a focus (and beside one).
const areaSets = [
  { hips: 1, shoulders: 0.5 }, { spine: 1, neck: 0.6, shoulders: 0.6 }, { ankles: 1, calves: 1, knees: 0.3 }, { wrists: 1, shoulders: 1, chest: 0.5 },
  { shoulders: 0.5, hips: 1 }, { hams: 1 }, { neck: 1, scap: 0.4 }, { adds: 0.9, hips: 0.9, hams: 0.9, spine: 0.2 },
  { hips: 1, hams: 0 }, { hips: 0, spine: 0 }, {}, { hips: 1, elbows: 0.8 }, { elbows: 1, hips: 0.5 },
];
areaSets.forEach((areas, i) => {
  add({ date: day(i), shape: 'focus', minutes: 20, areas, gear: ['wall'] });
  add({ date: day(i + 1), shape: ['recover', 'wind', 'cooldown', 'wake', 'primer', 'reset'][i % 6], minutes: [30, 20, 12, 10, 8, 5][i % 6], areas, gear: i % 2 ? [] : ['wall', 'band'] });
});
add({ date: day(2), shape: 'focus', minutes: 20, focus: 'lower', areas: { shoulders: 1, chest: 0.7 }, gear: ['wall'] });
add({ date: day(2), shape: 'focus', minutes: 20, focus: 'mine', areas: { shoulders: 1, chest: 0.7 }, gear: ['wall'] });
add({ date: day(2), shape: 'focus', minutes: 20, focus: '', areas: { shoulders: 1, chest: 0.7 } });

// The planner's rung for an area.
const rungs = [{ hips: 'control' }, { hips: 'load', hams: 'load' }, { shoulders: 'control', spine: 'load' }, { hips: 'load', hams: 'control', spine: 'control', shoulders: 'load' },
  { hips: 'access', ankles: 'load' }, { neck: 'load' }, { hips: '' }, { hips: 'heavy' }, { neck: 'heavy' }];
rungs.forEach((rung, i) => { for (const focus of ['lower', 'upper', 'full']) add({ date: day(i + 3), shape: i % 3 === 2 ? 'recover' : 'focus', focus, minutes: 20 + 10 * (i % 2), gear: ['wall'], rung }); });
const everyLoad = Object.fromEntries(['ankles', 'calves', 'knees', 'hips', 'hams', 'adds', 'spine', 'shoulders', 'chest', 'scap', 'wrists', 'neck'].map(a => [a, 'load']));
for (const shape of Object.keys(SHAPES)) add({ date: day(5), shape, focus: 'full', minutes: shape === 'reset' ? 5 : shape === 'primer' || shape === 'wake' ? 10 : 20, gear: ['wall', 'bar'], rung: everyLoad });
add({ date: day(5), shape: 'focus', minutes: 20, areas: { hips: 1, hams: 0.8 }, rung: { hips: 'load', hams: 'load' }, gear: ['wall'] });
add({ date: day(6), shape: 'focus', minutes: 30, areas: { hips: 1, hams: 0.8 }, rung: { hips: 'control', hams: 'load' }, gear: ['wall', 'band', 'bar', 'roller', 'step'] });

// What to leave out.
for (const avoid of [['w'], ['k'], ['w', 'k'], ['f', 'e'], ['t'], ['q'], ['n'], ['pk'], ['c'], ['am', 'bal'], ['zz']])
  for (const [shape, minutes, focus] of [['focus', 20, 'full'], ['recover', 30, 'lower'], ['wake', 10, 'upper'], ['wind', 20, 'full']]) add({ date: day(7), shape, focus, minutes, gear: ['wall'], avoid });

// A style or an arc asked for by name, the shape's own or not.
for (const style of ['flow', 'hold', 'control', 'move', 'still', '']) for (const [shape, minutes] of [['focus', 20], ['recover', 30], ['cooldown', 12], ['wind', 20], ['wake', 10], ['primer', 8], ['reset', 3], ['reset', 1]])
  add({ date: day(8), shape, focus: ['lower', 'upper', 'full'][(style.length + minutes) % 3], minutes, gear: ['wall'], style });
for (const arc of ['down', 'floor', 'up', 'stand', 'sideways', '']) for (const [shape, minutes] of [['focus', 20], ['recover', 30], ['cooldown', 12], ['wind', 20], ['wake', 10], ['primer', 8], ['reset', 5]])
  add({ date: day(9), shape, focus: ['lower', 'upper', 'full'][(arc.length + minutes) % 3], minutes, gear: ['wall', 'bar'], arc });
for (const [style, arc] of [['hold', 'up'], ['move', 'stand'], ['control', 'floor'], ['flow', 'down'], ['still', 'up'], ['still', 'stand']])
  for (const [shape, minutes] of [['focus', 20], ['reset', 3], ['wake', 8], ['shape', 20]]) add({ date: day(10), shape, focus: 'full', minutes, gear: [], style, arc });

// Another one, the time of day, the four-week block, odd lengths, odd kit, odd dates.
for (let again = 1; again <= 4; again++) for (const [shape, minutes, focus] of [['focus', 20, 'lower'], ['wake', 10, 'full'], ['reset', 5, 'upper']]) add({ date: day(0), shape, focus, minutes, gear: ['wall'], again });
for (const slot of ['am', 'pm', 'after']) for (const [shape, minutes, focus] of [['focus', 20, 'lower'], ['wind', 20, 'full'], ['primer', 8, 'upper']]) add({ date: day(0), slot, shape, focus, minutes, gear: ['wall'] });
for (const block of ['2026-12-07', '2027-01-04', '2027-02-01', '2027-03-01', '2027-03-29', '2027-04-26', '1969-06-02', '']) for (const focus of ['lower', 'upper', 'full']) add({ date: day(11), block, shape: 'focus', focus, minutes: 20, gear: ['wall'] });
for (const minutes of [0, 1, 2, 4, 7, 25, 45, 60, 90]) for (const [shape, focus] of [['focus', 'full'], ['wind', 'lower'], ['wake', 'upper'], ['reset', 'full'], ['cooldown', 'lower']]) add({ date: day(12), shape, focus, minutes, gear: ['wall'] });
for (const gear of [['roller'], ['band'], ['bar'], ['step', 'roller', 'wall', 'band', 'bar']]) for (const [shape, minutes, focus] of [['focus', 30, 'upper'], ['recover', 40, 'lower'], ['primer', 10, 'full']]) add({ date: day(13), shape, focus, minutes, gear });
for (const date of ['1969-12-30', '1970-01-01', '2028-02-29', '2031-12-31', 'today', '2027-13-01', '']) for (const [shape, minutes] of [['focus', 20], ['reset', 5], ['wake', 10]]) add({ date, shape, focus: 'lower', minutes, gear: ['wall'] });
add({ date: day(0), shape: 'stroll', focus: 'full', minutes: 20 });
add({ date: day(0), shape: 'focus', focus: 'legs', minutes: 20 });
add({ date: day(0), shape: 'focus', minutes: 20 });
add({ date: day(0), shape: 'focus', focus: 'lower', minutes: 20, gear: ['wall'], history: [{ date: day(-2), focus: 'upper', shape: 'focus', style: 'flow', arc: 'down', moves: ['pigeon'] }, { date: day(-4), focus: 'lower', shape: 'recover', style: 'hold', arc: 'floor', moves: ['pigeon'] }] });

// ---- the answers, with history fed back the way the app will ----
const table = new Map(), strings = [];
const S = s => { if (s === null || s === undefined) return null; if (!table.has(s)) { table.set(s, strings.length); strings.push(s); } return table.get(s); };
const fields = ['id', 'name', 'side', 'base', 'secs', 'reps', 'per', 'ready', 'phase', 'chain', 'cue', 'method', 'anchor'];
const packInput = o => { const x = { ...o }; if (o.areas) x.areas = Object.entries(o.areas); if (o.history) x.history = o.history.map(h => ({ ...h, moves: h.moves.map(S) })); return x; };
const packSession = s => ({ date: s.date, shape: s.shape, focus: s.focus, style: s.style, arc: s.arc, minutes: s.minutes, seconds: s.seconds, anchor: s.anchor,
  steps: s.steps.map(x => { for (const k of Object.keys(x)) if (!fields.includes(k)) throw new Error('a step field the dump does not know: ' + k);
    return [S(x.id), S(x.name), S(x.side), S(x.base), x.secs, x.reps, x.per, x.ready, S(x.phase), S(x.chain), S(x.cue), S(x.method), x.anchor ? 1 : 0]; }),
  moves: s.moves.map(S) });
const answers = [];
const run = o => { let s = null, threw; try { s = compose(o, lib); } catch (e) { threw = e.message; }
  const a = { input: packInput(o), session: s ? packSession(s) : null }; if (!s) a.threw = threw === undefined ? 'null' : threw; answers.push(a); return s; };
for (const o of inputs) run(o);

// A run of sessions of one kind, each told what the ones before it did (flow-test.mjs's fortnight, and a few more).
const chain = (n, step, make) => { const history = [];
  for (let i = 0; i < n; i++) { const s = run({ ...make(i), date: day(i * step), history: history.map(h => ({ ...h })) });
    if (s) history.unshift({ date: s.date, focus: s.focus, shape: s.shape, style: s.style, arc: s.arc, moves: s.moves }); } };
for (const focus of ['lower', 'upper', 'full']) chain(12, 2, i => ({ block: day(Math.floor(i * 2 / 28) * 28), shape: 'focus', focus, minutes: 20, gear: ['wall'] }));
chain(8, 1, () => ({ shape: 'recover', focus: 'full', minutes: 30, gear: ['wall', 'band', 'bar'] }));
chain(8, 1, () => ({ shape: 'wind', focus: 'lower', minutes: 20, gear: [] }));
chain(8, 1, () => ({ shape: 'wake', focus: 'full', minutes: 10, gear: ['wall'] }));
chain(6, 1, () => ({ shape: 'primer', focus: 'upper', minutes: 8, gear: ['wall', 'bar'] }));
chain(6, 1, () => ({ shape: 'reset', focus: 'full', minutes: 5, gear: [] }));
chain(8, 3, () => ({ shape: 'focus', minutes: 20, areas: { hips: 1, spine: 0.7, ankles: 0.4 }, gear: ['wall'], rung: { hips: 'control' } }));
// Two kinds of session taking turns: each only looks back at its own kind.
chain(10, 1, i => i % 2 ? { shape: 'cooldown', focus: 'lower', minutes: 12, gear: ['wall'] } : { shape: 'focus', focus: 'lower', minutes: 30, gear: ['wall'] });

const ansText = '{\n"fields": ' + one(fields) + ',\n"strings": ' + one(strings) + ',\n"answers": [\n' + answers.map(one).join(',\n') + '\n]\n}\n';
fs.writeFileSync(root + 'spec/flow.json', libText);
fs.writeFileSync(root + 'spec/flow-answers.json', ansText);
const none = answers.filter(a => !a.session);
console.log(`spec/flow.json: ${libraryOut.moves.length} moves, ${libraryOut.chains.length} chains, ${(libText.length / 1024).toFixed(0)} KB`);
console.log(`spec/flow-answers.json: ${answers.length} answers, ${none.length} with no session, ${strings.length} strings, ${(ansText.length / 1024).toFixed(0)} KB`);
