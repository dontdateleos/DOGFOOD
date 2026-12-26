// Checks the composer over a few thousand sessions: every one valid, the same input gives the same session,
// and a run of sessions on the same focus changes from one to the next while the anchor stays.
import { compose, library, SHAPES, LEVEL, cost } from './flow.mjs';
const lib = library(); let n = 0, bad = []; const t0 = Date.now();
const day = i => new Date(Date.UTC(2027, 0, 4) + i * 864e5).toISOString().slice(0, 10);
const cases = [['focus', [15, 20, 30]], ['recover', [20, 30, 40]], ['cooldown', [8, 12]], ['wind', [15, 20, 30]], ['wake', [8, 10, 12]], ['primer', [6, 8, 10]], ['reset', [3, 5]]];
const stats = {};
for (const [shape, mins] of cases) for (const minutes of mins) for (const focus of ['lower', 'upper', 'full']) for (const gear of [[], ['wall'], ['wall', 'band', 'bar']]) for (let d = 0; d < 6; d++) {
  const o = { date: day(d * 3), shape, focus, minutes, gear }; let s;
  try { s = compose(o, lib); } catch (e) { bad.push(`${shape} ${focus} ${minutes} [${gear}] ${o.date}: ${e.message}`); continue; }
  n++;
  const again = compose(o, lib); if (JSON.stringify(again.steps) !== JSON.stringify(s.steps)) bad.push('not the same twice: ' + JSON.stringify(o));
  const k = shape; stats[k] ??= { n: 0, travel: 0, steps: 0, turns: 0, off: 0, cover: 0 };
  stats[k].n++; stats[k].travel += s.travel / s.steps.length; stats[k].steps += s.steps.length; stats[k].turns += s.reversals; stats[k].off += Math.abs(s.seconds - minutes * 60); stats[k].cover += s.cover;
  const say = w => bad.push(`${shape} ${focus} ${minutes} ${o.date}: ${w}`);
  if (Math.abs(s.seconds - minutes * 60) > Math.max(25, minutes * 60 * 0.04)) say('length ' + s.seconds);
  for (const x of s.steps) { const m = lib.moves[x.id];
    if (m.needs && !gear.includes(m.needs)) say('needs ' + m.needs + ': ' + x.id);
    if (x.secs < 8) say('too short: ' + x.id + ' ' + x.secs);
    if (shape === 'wake' && m.flags.has('f')) say('deep fold first thing: ' + x.id);
    if (shape === 'reset' && LEVEL[x.base] < 2) say('on the floor in a standing reset: ' + x.id);
    if (shape === 'wind' && x.phase === 'work' && !m.flags.has('q') && !m.flags.has('c')) say('not quiet: ' + x.id);
    if ((shape === 'primer' || shape === 'wake') && m.method === 'P' && x.secs > 30) say('long hold before training: ' + x.id); }
  const L = s.steps.filter(x => x.side === 'L').map(x => x.id + x.secs).sort().join(), R = s.steps.filter(x => x.side === 'R').map(x => x.id + x.secs).sort().join(); if (L !== R) say('sides differ');
  const last = s.steps[s.steps.length - 1]; if (['wake', 'primer', 'reset'].includes(shape) ? LEVEL[last.base] < 3 : ['focus', 'recover', 'wind', 'cooldown'].includes(shape) && LEVEL[last.base] > 0) say('ends in the wrong place: ' + last.base);
  const ids = s.steps.filter(x => !lib.moves[x.id].flags.has('c') && !lib.moves[x.id].flags.has('hub') && lib.moves[x.id].method !== 'R').map(x => x.id + (x.side || '')); if (new Set(ids).size !== ids.length) say('a move twice: ' + ids.filter((x, i) => ids.indexOf(x) !== i));
}
// A fortnight of the same focus, with what was done fed back in.
const vary = {};
for (const focus of ['lower', 'upper', 'full']) { const history = []; const row = [];
  for (let i = 0; i < 12; i++) { let s; try { s = compose({ date: day(i * 2), block: day(Math.floor(i * 2 / 28) * 28), shape: 'focus', focus, minutes: 20, gear: ['wall'], history }, lib); } catch (e) { bad.push(e.message); continue; }
    row.push(s); history.unshift({ date: s.date, focus: s.focus, shape: s.shape, style: s.style, arc: s.arc, moves: s.moves }); }
  let same = 0, styles = 0; for (let i = 1; i < row.length; i++) { const a = new Set(row[i - 1].workMoves), b = row[i].workMoves; same += b.filter(x => a.has(x)).length / b.length; if (row[i].style === row[i - 1].style) styles++; }
  vary[focus] = { shared: +(same / 11).toFixed(2), sameStyleTwice: styles, anchors: [...new Set(row.map(s => s.anchor))].join(','), distinct: new Set(row.flatMap(s => s.moves)).size, sharedWithOneBefore: +(same / 11).toFixed(2), styles: row.map(s => s.style[0]).join('') };
  if (same / 11 > 0.35) bad.push(focus + ': sessions too alike, ' + (same / 11).toFixed(2));
  if (styles > 0) bad.push(focus + ': the same style twice running');
  if (new Set(row.map(s => s.anchor)).size !== 1) bad.push(focus + ': the anchor changed inside a block');
}
for (const k in stats) { const x = stats[k]; console.log(k.padEnd(9), 'sessions', String(x.n).padStart(4), ' steps', (x.steps / x.n).toFixed(1).padStart(5), ' travel per step', (x.travel / x.n).toFixed(2), ' turns', (x.turns / x.n).toFixed(2), ' off the clock', (x.off / x.n).toFixed(1) + ' s', ' cover', (x.cover / x.n).toFixed(2)); }
console.log(vary);
console.log(`${n} sessions, ${Object.keys(lib.moves).length} moves, ${lib.chains.length} chains, ${((Date.now() - t0) / 1000).toFixed(1)} s`);
if (bad.length) { console.log(bad.length + ' FAILED'); console.log([...new Set(bad.map(b => b.replace(/\d{4}-\d\d-\d\d/, '')))].slice(0, 40).join('\n')); process.exit(1); }
console.log('all passed');
