/* SPEC TOKENS — the Studio look, read off the running page by tools/spec-dump.mjs.

   Evaluated once per theme (White, Studio Black) and per tab. Nothing is read from the CSS
   source: the page is asked what it actually computes, so the thousands of overriding rules
   collapse into the values that reach the screen. The tool merges the results into
   spec/tokens.json.

   The value is { seed, survey }. seed() writes a made-up lifter (setup, a goal, three weeks of
   sessions and mornings) and builds two weeks, so the screens are full rather than first-run;
   the tool reloads, then calls survey(tab) on each tab. */
({
seed: async () => {
  const put = (k, v) => window.storage.set(k, JSON.stringify(v));
  const ago = n => shiftDateStr(todayStr, -n);
  await put('settings:trainingSetup', { availableDays: ['Mon', 'Wed', 'Fri', 'Sat'], sessionLength: '60', multiSessionOk: false, finishers: false });
  await put('goals:' + todayStr, { date: todayStr, list: [{ type: 'strength', detail: 'Stronger' }, { type: 'running', detail: 'Run' }], skillGoals: [] });
  for (let i = 27; i >= 0; i--) {
    await put(`entry:${ago(i)}`, { date: ago(i), durationHrs: 7 + (i % 5) * 0.2, wakeTimeOura: 10 + (i % 7) * 3, restingHR: 50 + (i % 4), hrvOura: 55 + (i % 6) });
    if (i % 2 === 1) await put(`training:${ago(i)}:t${i}`, i % 4 === 1
      ? { date: ago(i), type: 'run', runType: 'easy', distanceKm: 6, durationMin: 36, timestamp: Date.now() - i * 864e5 }
      : { date: ago(i), type: 'strength', workoutTag: 'full_body', timestamp: Date.now() - i * 864e5, totalVolume: 2000,
          exercises: [{ name: 'Back Squat', area: 'quads_knees', sets: 4, reps: 5, weight: 90 + (27 - i), repsPerSet: [5, 5, 5, 5], volume: 1800 }] });
  }
  await generateMultiWeekProgram(2, 'auto', { includeStrength: true, includeMobility: true, includeRunning: true });
},
survey: async (tab) => {
  const VARS = ['--tb', '--st-paper', '--st-ink', '--st-line', '--st-dim', '--st-hl', '--st-font', '--band', '--field', '--ground', '--ink', '--dim', '--label', '--bg'];
  const root = getComputedStyle(document.documentElement), body = getComputedStyle(document.body);
  const vars = {};
  for (const v of VARS) { const x = (body.getPropertyValue(v) || root.getPropertyValue(v) || '').trim(); if (x) vars[v] = x; }

  const visible = el => { const r = el.getBoundingClientRect(); const s = getComputedStyle(el);
    return r.width > 0 && r.height > 0 && s.visibility !== 'hidden' && s.display !== 'none' && +s.opacity > 0; };
  const label = el => el.tagName.toLowerCase() + (el.id ? '#' + el.id : '') + [...el.classList].slice(0, 2).map(c => '.' + c).join('');
  const ownText = el => [...el.childNodes].filter(n => n.nodeType === 3).map(n => n.textContent).join('').replace(/\s+/g, ' ').trim();
  const bump = (m, k, ex) => { const e = m.get(k) || { n: 0, example: ex }; e.n++; m.set(k, e); };
  const top = (m, n, keyName) => [...m.entries()].sort((a, b) => b[1].n - a[1].n || (a[0] < b[0] ? -1 : 1)).slice(0, n)
    .map(([k, e]) => ({ [keyName]: k, count: e.n, example: e.example }));

  const els = [...document.querySelectorAll('header *, main *, nav *, #s2banner *')].filter(visible);
  const type = new Map(), radii = new Map(), colours = new Map(), fills = new Map(), pads = new Map(), gaps = new Map();
  for (const el of els) {
    const s = getComputedStyle(el);
    const t = ownText(el);
    if (t) {
      bump(type, [s.fontSize, s.fontWeight, s.lineHeight, s.letterSpacing, s.textTransform, s.fontFamily.split(',')[0].replace(/["']/g, '').trim()].join(' | '), label(el));
      bump(colours, s.color, label(el));
    }
    if (s.backgroundColor !== 'rgba(0, 0, 0, 0)') bump(fills, s.backgroundColor, label(el));
    if (s.borderRadius !== '0px') bump(radii, s.borderRadius, label(el));
    for (const p of [s.paddingTop, s.paddingRight, s.paddingBottom, s.paddingLeft]) if (p !== '0px') bump(pads, p, label(el));
    if (s.display.includes('flex') || s.display.includes('grid')) { if (s.rowGap !== 'normal' && s.rowGap !== '0px') bump(gaps, s.rowGap, label(el)); }
  }
  /* The side gutter: how far the first visible block in the open panel sits from the edge. */
  const panel = document.querySelector(`#panel-${tab}`) || document.querySelector('main');
  let gutter = null;
  if (panel) { const kids = [...panel.querySelectorAll('*')].filter(visible).filter(e => e.getBoundingClientRect().width > 200);
    const lefts = kids.map(e => Math.round(e.getBoundingClientRect().left)).filter(x => x > 0);
    if (lefts.length) gutter = Math.min(...lefts); }
  /* A black pill: any visible button with a fully rounded end. */
  const pills = els.filter(e => e.tagName === 'BUTTON').map(e => [e, getComputedStyle(e)])
    .filter(([e, s]) => parseFloat(s.borderRadius) >= e.getBoundingClientRect().height / 2 - 1 && e.getBoundingClientRect().height >= 28)
    .map(([e, s]) => ({ example: label(e), height: Math.round(e.getBoundingClientRect().height), background: s.backgroundColor, color: s.color,
      fontSize: s.fontSize, fontWeight: s.fontWeight, letterSpacing: s.letterSpacing, textTransform: s.textTransform, padding: `${s.paddingTop} ${s.paddingRight}`, borderRadius: s.borderRadius }));
  const pillKinds = new Map(); for (const p of pills) { const k = JSON.stringify({ ...p, example: undefined }); if (!pillKinds.has(k)) pillKinds.set(k, p); }

  return {
    vars,
    body: { background: body.backgroundColor, color: body.color, fontFamily: body.fontFamily, fontSize: body.fontSize, fontWeight: body.fontWeight },
    gutter,
    type: top(type, 30, 'style'),
    textColours: top(colours, 12, 'colour'),
    fills: top(fills, 12, 'colour'),
    radii: top(radii, 15, 'radius'),
    padding: top(pads, 15, 'value'),
    gaps: top(gaps, 10, 'value'),
    pills: [...pillKinds.values()].slice(0, 8),
  };
}
})
