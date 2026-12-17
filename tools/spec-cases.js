/* SPEC CASES — the answer files beyond the scorer. Evaluated inside the running app by
   tools/spec-dump.mjs, on a page whose clock is frozen at SPEC_TODAY in Brisbane time, so
   "today", "last week" and every date a case writes are the same on every run.

   Every training history here is made up. Each case starts from empty storage, writes its own
   history, calls the engine and records what comes back. A Swift port is conformant when it
   gives the same answers from the same histories.

   The value of the expression is an object: { <area>: { cases: [...] } }, one file per area.
   Kept as plain script (no imports) because it runs in the page, not in node. */
(async () => {
  /* ---------- helpers ---------- */
  const wipe = async () => {
    const res = await window.storage.list('');
    for (const k of (res && res.keys) || []) await window.storage.delete(k);
  };
  const put = (k, v) => window.storage.set(k, typeof v === 'string' ? v : JSON.stringify(v));
  const ago = n => shiftDateStr(todayStr, -n);
  /* A small seeded generator, so "noise" in a history is the same noise every run. */
  const rng = seed => () => { seed |= 0; seed = seed + 0x6D2B79F5 | 0; let t = Math.imul(seed ^ seed >>> 15, 1 | seed);
    t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; };
  const r1 = (x, d = 1) => Math.round(x * 10 ** d) / 10 ** d;
  /* Strip what a port should not have to reproduce: functions, DOM nodes, and the long
     explanatory sentences that are copy rather than engine output are kept (they are the
     contract for what the screen says), but undefined is dropped by JSON as usual. */
  const clean = v => JSON.parse(JSON.stringify(v, (k, x) =>
    typeof x === 'function' ? '[fn]' : (x instanceof Set ? [...x] : (x instanceof Map ? Object.fromEntries(x) : x))));
  const safe = async f => { try { return clean(await f()); } catch (e) { return { threw: String(e && e.message || e) }; } };

  const strengthEx = (name, area, sets, reps, weight, extra = {}) =>
    ({ name, area, sets, reps, weight, repsPerSet: Array(sets).fill(reps), volume: sets * reps * weight, ...extra });
  const logStrength = (daysAgo, tag, exercises, id = 's') => put(`training:${ago(daysAgo)}:${id}${daysAgo}`, {
    date: ago(daysAgo), type: 'strength', timestamp: Date.now() - daysAgo * 864e5, workoutTag: tag,
    exercises, totalVolume: exercises.reduce((a, e) => a + e.volume, 0) });
  const logRun = (daysAgo, runType, km, min) => put(`training:${ago(daysAgo)}:r${daysAgo}`, {
    date: ago(daysAgo), type: 'run', timestamp: Date.now() - daysAgo * 864e5, runType, distanceKm: km, durationMin: min });

  /* ---------- the made-up histories ---------- */
  /* Mornings: sleep, HRV, resting HR, with seeded day-to-day noise. `ill` bends the last days. */
  async function seedMornings(days, seed, opt = {}) {
    const R = rng(seed);
    for (let i = days - 1; i >= 0; i--) {
      const sick = opt.illFrom != null && i <= opt.illFrom;
      const n = () => R() - 0.5;
      await put(`entry:${ago(i)}`, {
        date: ago(i),
        durationHrs: r1(7.4 + n() * 1.2 - (sick ? 0.6 : 0)),
        wakeTimeOura: Math.round(18 + n() * 14),
        hrvOura: Math.round((opt.hrv || 58) * (sick ? 0.74 : 1) + n() * 10),
        restingHR: Math.round((opt.rhr || 52) + (sick ? 7 : 0) + n() * 3),
        respiratoryRate: r1(14.2 + (sick ? 1.6 : 0) + n() * 0.5),
        temperatureDeviation: r1((sick ? 0.5 : 0) + n() * 0.15, 2),
        spo2: Math.round(97 - (sick ? 2 : 0) + n()),
        ...(opt.unwellToday && i === 0 ? { unwell: 1 } : {}),
      });
    }
  }
  /* Eight weeks of three lifting days, a slow climb on the main lifts. */
  async function seedLifter() {
    for (let w = 7; w >= 0; w--) {
      const base = w * 7 + 2;          // Monday-ish, Wednesday-ish, Friday-ish of each past week
      const k = 7 - w;                 // weeks of progress so far
      await logStrength(base + 4, 'legs', [strengthEx('Back Squat', 'quads_knees', 4, 5, 90 + 2.5 * k), strengthEx('Romanian Deadlift', 'hamstrings', 3, 8, 70 + 2.5 * Math.floor(k / 2))]);
      await logStrength(base + 2, 'push', [strengthEx('Bench Press', 'chest', 4, 6, 70 + 1.25 * k), strengthEx('Overhead Press', 'front_delts', 3, 8, 40 + 1.25 * Math.floor(k / 2))]);
      if (base > 2) await logStrength(base, 'pull', [strengthEx('Barbell Row', 'thoracic', 4, 8, 60 + 1.25 * k), strengthEx('Lat Pulldown', 'thoracic', 3, 10, 55)]);
    }
  }
  /* Eight weeks of four runs, mileage rising about 8% a week, a long run each weekend. */
  async function seedRunner() {
    for (let w = 7; w >= 0; w--) {
      const f = Math.pow(1.08, 7 - w);
      const base = w * 7;
      await logRun(base + 6, 'easy', r1(6 * f), Math.round(6 * f * 6.2));
      await logRun(base + 4, 'tempo', r1(7 * f), Math.round(7 * f * 5.1));
      if (base + 2 > 0) await logRun(base + 2, 'easy', r1(5 * f), Math.round(5 * f * 6.3));
      if (base + 1 > 0) await logRun(base + 1, 'long', r1(12 * f), Math.round(12 * f * 6.5));
    }
  }
  const setup = (s) => put('settings:trainingSetup', { availableDays: ['Mon', 'Wed', 'Fri'], sessionLength: '60', multiSessionOk: false, finishers: false, ...s });
  const goals = (list) => put('goals:' + todayStr, { date: todayStr, list, skillGoals: [] });
  const readPlan = async (dates) => {
    const out = [];
    for (const d of dates) for (const sl of ['am', 'pm']) {
      try { out.push({ date: d, slot: sl, block: JSON.parse((await window.storage.get(`weekplan:${d}:${sl}`)).value) }); } catch (e) {}
    }
    return out;
  };
  /* Every record a case wrote before the engine ran, so a port can replay the same history:
     key -> stored value, keys sorted, JSON values parsed. */
  const snapshot = async () => {
    const res = await window.storage.list('');
    const keys = [...((res && res.keys) || [])].sort();
    const out = {};
    for (const k of keys) { const v = (await window.storage.get(k)).value; try { out[k] = JSON.parse(v); } catch (e) { out[k] = v; } }
    return out;
  };
  const libId = (pred) => Object.keys(EXERCISE_LIBRARY).sort().find(i => pred(EXERCISE_LIBRARY[i]));

  const out = {};

  /* =============== PLAN GENERATION =============== */
  {
    const cases = [];
    const gen = async (name, desc, seed) => {
      await wipe(); await seed();
      const stored = await snapshot();
      const weeks = await safe(() => generateMultiWeekProgram(2, 'auto', { includeStrength: true, includeMobility: true, includeRunning: true }));
      const dates = [...getWeekDatesForOffset(0), ...getWeekDatesForOffset(1)];
      cases.push({ name, description: desc, stored, weeks: Array.isArray(weeks) ? weeks.map(w => ({ weekNum: w.weekNum, isDeload: w.isDeload, blockPhase: w.blockPhase, weekStart: w.weekStart, result: w.result })) : weeks, plan: await readPlan(dates) });
    };
    await gen('no setup', 'Nothing set up: the generator refuses and says why', async () => {});
    await gen('no goals', 'Days set, no goal: refuses', async () => { await setup({}); });
    await gen('strength 3x60 new', 'Strength goal, Mon/Wed/Fri, 60 minutes, no history', async () => {
      await setup({}); await goals([{ type: 'strength', detail: 'Stronger' }]); });
    await gen('strength 3x60 with history', 'Same, after eight weeks of logged lifting', async () => {
      await setup({}); await goals([{ type: 'strength', detail: 'Stronger' }]); await seedLifter(); await seedMornings(56, 11); });
    await gen('hypertrophy 4x45', 'Muscle goal, four 45-minute days', async () => {
      await setup({ availableDays: ['Mon', 'Tue', 'Thu', 'Sat'], sessionLength: '45' }); await goals([{ type: 'hypertrophy', detail: 'Bigger' }]); });
    await gen('strength + running 6 days', 'Strength and running, six days, 45 minutes, mobility in the morning', async () => {
      await setup({ availableDays: ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'], sessionLength: '45', mobilitySlot: 'am' });
      await goals([{ type: 'strength', detail: 'Stronger' }, { type: 'running', detail: 'Run' }]); });
    await gen('running only 4 days', 'Running goal only, four days, after eight weeks of runs', async () => {
      await setup({ availableDays: ['Tue', 'Thu', 'Sat', 'Sun'], sessionLength: '60' }); await goals([{ type: 'running', detail: 'Run' }]); await seedRunner(); });
    await gen('20 min bodyweight', 'Strength, three 20-minute days, bodyweight only', async () => {
      await setup({ sessionLength: '20', bodyweightAll: true }); await goals([{ type: 'strength', detail: 'Stronger' }]); });
    await gen('two-a-days allowed', 'Strength and running, four days, more than one session a day allowed', async () => {
      await setup({ availableDays: ['Mon', 'Wed', 'Fri', 'Sat'], sessionLength: '60', multiSessionOk: true });
      await goals([{ type: 'strength', detail: 'Stronger' }, { type: 'running', detail: 'Run' }]); });
    out.plan = { description: 'generateMultiWeekProgram(2, "auto", all on): what each week returns and every weekplan block it writes', cases };
  }

  /* =============== PROGRESSION =============== */
  {
    const cases = [];
    const orig = window.getLoggedHistoryForExercise;
    const mk = (reps, w, daysAgo, effort, sets = 3) => ({ date: ago(daysAgo), weight: w, reps, repsPerSet: Array(sets).fill(reps), sets, effort: effort ? { level: effort } : null });
    const bench = { exerciseId: 'x', name: 'Bench Press', area: 'chest', repLow: 8, repHigh: 12 };
    const squat = { exerciseId: 'x', name: 'Back Squat', area: 'quads_knees', repLow: 3, repHigh: 6 };
    const lateral = { exerciseId: 'lateral_raise', name: 'Lateral Raise', area: 'side_delts' };
    const run = async (name, ex, focus, hist) => {
      window.getLoggedHistoryForExercise = async () => hist;
      cases.push({ name, exercise: ex, focus, history: hist, out: await safe(() => suggestProgression(ex, SESSION_FOCUS_INFO[focus])) });
    };
    await wipe();
    await run('no history', bench, 'hypertrophy', []);
    await run('one session', bench, 'hypertrophy', [mk(10, 60, 2)]);
    await run('rising reps', bench, 'hypertrophy', [mk(10, 60, 2), mk(9, 60, 5), mk(8, 60, 9)]);
    await run('top of range', bench, 'hypertrophy', [mk(12, 60, 2), mk(11, 60, 5)]);
    await run('two flat is not a plateau', bench, 'hypertrophy', [mk(8, 60, 2), mk(8, 60, 5)]);
    await run('three flat is a plateau', bench, 'hypertrophy', [mk(8, 60, 2), mk(8, 60, 5), mk(8, 60, 9)]);
    await run('same reps, easier', bench, 'hypertrophy', [mk(9, 60, 2, 'submaximal'), mk(9, 60, 5, 'moderate'), mk(9, 60, 9, 'near_failure')]);
    await run('below range', bench, 'hypertrophy', [mk(6, 65, 2), mk(7, 65, 5)]);
    await run('long gap', bench, 'hypertrophy', [mk(10, 60, 40), mk(10, 60, 44)]);
    await run('strength focus top', squat, 'strength', [mk(6, 100, 2, null, 4), mk(5, 100, 6, null, 4)]);
    await run('strength focus flat', squat, 'strength', [mk(4, 100, 2, null, 4), mk(4, 100, 6, null, 4), mk(4, 100, 10, null, 4)]);
    await run('power focus', squat, 'power', [mk(3, 90, 2, null, 5), mk(3, 90, 6, null, 5)]);
    await run('lateral no range', lateral, 'hypertrophy', [mk(12, 8, 2), mk(12, 8, 5)]);
    await run('lateral top', { ...lateral, repLow: 12, repHigh: 20 }, 'hypertrophy', [mk(20, 8, 2), mk(20, 8, 5)]);
    await run('bodyweight', { exerciseId: 'x', name: 'Push-up', area: 'chest', repLow: 8, repHigh: 15 }, 'general', [mk(15, 0, 2), mk(14, 0, 5)]);
    window.getLoggedHistoryForExercise = orig;
    out.progression = { description: 'suggestProgression(exercise, SESSION_FOCUS_INFO[focus]) against a given history of that exercise', cases };
  }

  /* =============== LOAD AND CHARGE =============== */
  {
    const cases = [];
    const one = async (name, desc, seed, dates = [todayStr]) => {
      await wipe(); await seed();
      const stored = await snapshot();
      const loads = {};
      for (const d of dates) loads[d] = await safe(() => computeLoad(d));
      const sr = await safe(() => computeSystemicReadiness(todayStr));
      const charge = await safe(async () => { const s = await computeSystemicReadiness(todayStr); return s && s.available ? computeCharge(s) : null; });
      cases.push({ name, description: desc, stored, load: loads,
        readiness: sr && !sr.threw ? { available: sr.available, shown: sr.shown, raw: sr.raw, percentile: sr.percentile, gate: sr.gate, gateReason: sr.gateReason } : sr,
        charge });
    };
    await one('empty', 'No data at all', async () => {});
    await one('mornings only', 'Eight weeks of mornings, no training', async () => { await seedMornings(56, 3); });
    await one('lifter', 'Eight weeks of lifting and mornings', async () => { await seedLifter(); await seedMornings(56, 11); }, [todayStr, ago(7), ago(28)]);
    await one('runner', 'Eight weeks of running and mornings', async () => { await seedRunner(); await seedMornings(56, 12); }, [todayStr, ago(7), ago(28)]);
    await one('lifter, hard session yesterday', 'Lifter plus a big leg day yesterday', async () => {
      await seedLifter(); await seedMornings(56, 11);
      await logStrength(1, 'legs', [strengthEx('Back Squat', 'quads_knees', 6, 5, 110), strengthEx('Romanian Deadlift', 'hamstrings', 5, 8, 90)], 'big'); });
    await one('lifter, lifted this morning', 'Lifter history plus a session logged today, so Charge has something to spend', async () => {
      await seedLifter(); await seedMornings(56, 11);
      await logStrength(0, 'legs', [strengthEx('Back Squat', 'quads_knees', 4, 5, 110), strengthEx('Romanian Deadlift', 'hamstrings', 3, 8, 90)], 'today'); });
    await one('runner, ran this morning', 'Runner history plus a tempo run today', async () => {
      await seedRunner(); await seedMornings(56, 12); await logRun(0, 'tempo', 9, 46); });
    out.load = { description: 'computeLoad(date), then computeSystemicReadiness(today) and computeCharge on it', cases };
  }

  /* =============== TIME ESTIMATES =============== */
  {
    const cases = [];
    const main = libId(e => e.category === 'main_strength' && (e.equipment || []).includes('barbell'));
    const second = libId(e => e.category === 'secondary_strength');
    const iso = libId(e => e.category === 'isolation');
    const mach = libId(e => (e.equipment || []).includes('machine') && e.category === 'isolation');
    const ex = (id, sets, extra = {}) => ({ exerciseId: id, name: EXERCISE_LIBRARY[id].name, sets, ...extra });
    const S = (focus, exercises, extra = {}) => ({ type: 'strength', details: { plannedFocus: focus, exercises, ...extra } });
    const blocks = [
      ['strength day', S('strength', [ex(main, 5), ex(second, 3), ex(iso, 3)])],
      ['hypertrophy day', S('hypertrophy', [ex(main, 4), ex(second, 3), ex(iso, 3), ex(mach, 3)])],
      ['power day', S('power', [ex(main, 5), ex(second, 3)])],
      ['no set counts', S('general', [ex(main, 0), ex(iso, 0)])],
      ['superset and drop set', S('hypertrophy', [ex(second, 3, { supersetGroup: 'a' }), ex(iso, 3, { supersetGroup: 'a', dropSet: true }), ex(mach, 3, { restPause: true })])],
      ['skipped for injury', S('hypertrophy', [ex(main, 4), { name: 'Skipped', skippedForInjury: true, sets: 3 }])],
      ['metcon', S('general', [ex(iso, 3)], { metcon: { minutes: 15 } })],
      ['empty strength', S('general', [])],
      ['easy 8 km', { type: 'run', details: { runType: 'easy', distanceKm: 8 } }],
      ['tempo 8 km', { type: 'run', details: { runType: 'tempo', distanceKm: 8 } }],
      ['intervals 6 km', { type: 'run', details: { runType: 'interval', distanceKm: 6 } }],
      ['long 18 km', { type: 'run', details: { runType: 'long', distanceKm: 18 } }],
      ['walk-run 30 min', { type: 'run', details: { runType: 'easy', durationMin: 30 } }],
      ['reps with own estimate', { type: 'run', details: { runType: 'interval', reps: { n: 6 }, estMin: 48 } }],
      ['run no distance', { type: 'run', details: { runType: 'hills' } }],
      ['mobility', { type: 'mobility', details: { stretches: [{ name: 'Couch stretch', holdSeconds: 45, sets: 2, sides: 2 }, { name: 'Cat-cow', reps: 10, sets: 2 }, { name: 'Pigeon', holdSeconds: 60 }] } }],
    ];
    const pace = { easy: 5.9, tempo: 4.9 };
    for (const [name, block] of blocks) for (const len of [null, 20, 30, 45, 60, 90]) {
      cases.push({ name, sessionLength: len, block,
        minutes: await safe(() => estimateSessionDuration(block, null, null, len)),
        minutesPersonalPace: block.type === 'run' ? await safe(() => estimateSessionDuration(block, pace, null, len)) : undefined });
    }
    const allowances = [null, 15, 20, 25, 30, 40, 45, 50, 60, 75, 90].map(len => ({ sessionLength: len,
      warmupAllowanceMin: warmupAllowanceMin(len), cooldownBudgetMin: cooldownBudgetMin(len) }));
    const runPrep = ['easy', 'recovery', 'long', 'tempo', 'interval', 'sprint', 'race', 'fartlek', 'hills', null].map(t => ({ runType: t, runPrepMin: runPrepMin(t) }));
    out.time = { description: 'estimateSessionDuration(block, personalPace, null, sessionLength) and the warm-up, cool-down and run-prep allowances', exerciseIds: { main, second, iso, mach }, cases, allowances, runPrep };
  }

  /* =============== WARM-UP AND COOL-DOWN =============== */
  {
    const cases = [];
    /* Each drill row as the screen lists it: its stage heading, its words and its dose. */
    const drills = id => [...document.querySelectorAll(`#${id} button.drill`)].map(el => {
      const st = el.querySelector('.drill-stage'), tx = el.querySelector('.drill-text'), ds = el.querySelector('.drill-dose');
      const dose = ds ? ds.textContent.trim() : null;
      let text = tx ? tx.textContent.trim() : '';
      if (dose && text.endsWith(dose)) text = text.slice(0, -dose.length).trim();
      return { stage: st ? st.dataset.stage : null, text, dose };
    });
    const one = async (name, desc, type, block, seed) => {
      await wipe(); await setup({ sessionLength: block.len || '60' }); await goals([{ type: 'strength', detail: 'Stronger' }]);
      if (seed) await seed();
      if (block.plan) await put(`weekplan:${todayStr}:am`, block.plan);
      /* Today's strength block is mirrored here, which is what the warm-up reads. */
      if (block.plan && block.plan.type === 'strength') await put(`planned_session:${todayStr}`, { date: todayStr, exercises: block.plan.details.exercises, workoutTag: block.plan.details.workoutTag });
      const stored = await snapshot();
      todaySessionType = type;
      /* A mobility day returns before drawing anything, so clear what the last case drew. */
      for (const id of ['warmupCards', 'mobilityCards']) { const el = document.getElementById(id); if (el) el.innerHTML = ''; }
      const areas = await safe(() => computeWarmupAreas());
      await safe(() => generateWarmup());
      await safe(() => generateMobility());
      cases.push({ name, description: desc, stored, sessionType: type, plan: block.plan || null, sessionLength: block.len || '60',
        areas: areas && !areas.threw ? { ordered: areas.ordered, priority: areas.priority, pinnedAreas: areas.pinnedAreas, mustKeep: areas.mustKeep, opener: areas.opener, loadFlagged: areas.loadFlagged, runFlagged: areas.runFlagged } : areas,
        plannedCooldown: await safe(() => plannedCooldownStretches()),
        warmup: drills('warmupCards'),
        cooldown: drills('mobilityCards') });
    };
    /* Library exercises, as the planner writes them. */
    const lib = (name, sets, reps) => {
      const id = Object.keys(EXERCISE_LIBRARY).sort().find(i => EXERCISE_LIBRARY[i].name === name);
      const e = id ? EXERCISE_LIBRARY[id] : {};
      return { exerciseId: id || null, name, area: e.area || null, secondaryArea: e.secondaryArea || null, movement: e.movement || null, sets, reps };
    };
    const legs = { type: 'strength', details: { plannedFocus: 'strength', workoutTag: 'legs', exercises: [lib('Back Squat', 4, 5), lib('Romanian Deadlift', 3, 8), lib('Walking Lunge', 3, 10)] } };
    const push = { type: 'strength', details: { plannedFocus: 'hypertrophy', workoutTag: 'push', exercises: [lib('Bench Press', 4, 6), lib('Overhead Press', 3, 8), lib('Lateral Raise', 3, 15)] } };
    await one('legs 60', 'Leg day, 60 minutes', 'strength', { plan: legs });
    await one('legs 30', 'Leg day, 30 minutes', 'strength', { plan: legs, len: '30' });
    await one('push 45', 'Push day, 45 minutes', 'strength', { plan: push, len: '45' });
    await one('push with cool-down', 'Push day with the planner\'s cool-down attached', 'strength', { plan: { ...push, details: { ...push.details, cooldown: [{ name: 'Doorway pec stretch', holdSeconds: 45, sets: 2 }] } } });
    await one('easy run', 'Easy 6 km run', 'run', { plan: { type: 'run', details: { runType: 'easy', distanceKm: 6 } } });
    await one('tempo run', 'Tempo 8 km run', 'run', { plan: { type: 'run', details: { runType: 'tempo', distanceKm: 8 } } });
    await one('intervals', 'Interval session', 'run', { plan: { type: 'run', details: { runType: 'interval', distanceKm: 7 } } });
    await one('half marathon long run', 'Long run of 21 km', 'run', { plan: { type: 'run', details: { runType: 'long', distanceKm: 21 } } });
    await one('legs after a heavy fortnight', 'Leg day on top of the lifter history', 'strength', { plan: legs }, async () => { await seedLifter(); });
    await one('mobility day', 'A mobility day has no separate warm-up', 'mobility', { plan: { type: 'mobility', details: { stretches: [] } } });
    todaySessionType = 'strength';
    out.warmup = { description: 'computeWarmupAreas(), then the drills generateWarmup() and generateMobility() put on Today, for today\'s planned session', cases };
  }

  /* =============== ILLNESS CHECK =============== */
  {
    const cases = [];
    const one = async (name, desc, seed) => {
      await wipe(); await seed();
      const stored = await snapshot();
      const win = await buildSignalWindow(todayStr, 60);
      const radar = await safe(() => illnessRadar(win));
      const sr = await safe(() => computeSystemicReadiness(todayStr));
      /* What the radar reads from the window, so a port can test the radar on its own before
         it has built the window. */
      const pick = e => e ? { restingHR: e.restingHR ?? null, respiratoryRate: e.respiratoryRate ?? null, temperatureDeviation: e.temperatureDeviation ?? null,
        spo2: e.spo2 ?? null, hrvApple: e.hrvApple ?? null, hrvGarmin: e.hrvGarmin ?? null, hrvOura: e.hrvOura ?? null } : null;
      const window = { dates: win.dates, baselineMask: win.baselineMask, hrvSource: win.hrvSource || null, hrvSourceSince: win.hrvSourceSince || null, entries: win.entries.map(pick) };
      cases.push({ name, description: desc, stored, window, radar, gate: sr && !sr.threw ? { available: sr.available, gate: sr.gate, gateReason: sr.gateReason, shown: sr.shown } : sr });
    };
    await one('empty', 'No mornings', async () => {});
    await one('too short', 'Nine mornings: not enough for a channel', async () => { await seedMornings(9, 5); });
    await one('steady', 'Sixty steady mornings', async () => { await seedMornings(60, 5); });
    await one('ill for one day', 'Steady, then one bad morning: needs two days', async () => { await seedMornings(60, 5, { illFrom: 0 }); });
    await one('ill for four days', 'Steady, then four mornings of high resting HR, low HRV, higher breathing and temperature', async () => { await seedMornings(60, 5, { illFrom: 3 }); });
    await one('said unwell', 'Steady mornings, but today marked unwell', async () => { await seedMornings(60, 5, { unwellToday: true }); });
    await one('ill and said unwell', 'Four ill mornings and marked unwell', async () => { await seedMornings(60, 5, { illFrom: 3, unwellToday: true }); });
    /* The CUSUM on its own, on plain series, so the core can be checked without a window. */
    const flat = Array.from({ length: 40 }, (_, i) => 52 + ((i * 7) % 5) - 2);
    const cusum = [
      ['flat', flat, 52, 1.5],
      ['step up 6', [...flat, 58, 59, 58, 60, 59], 52, 1.5],
      ['step down', [...flat, 46, 45, 46], 52, 1.5],
      ['with gaps', [...flat.slice(0, 20), null, null, ...flat.slice(20), 59, 60], 52, 1.5],
      ['zero sigma', [...flat, 60], 52, 0],
      ['short, falls back to mu', [52, 53, 60, 61, 62], 52, 1],
    ].map(([name, series, mu, sigma]) => ({ name, series, mu, sigma, alarms: cusumAlarms(series, mu, sigma, null) }));
    out.illness = { description: 'illnessRadar(buildSignalWindow(today, 60)) and the gate computeSystemicReadiness puts on the score; cusumAlarms on plain series', cases, cusum };
  }

  /* =============== WEEKLY REVIEW =============== */
  {
    const cases = [];
    const last = getWeekDatesForOffset(-1);
    const one = async (name, desc, seed) => {
      await wipe(); await seed();
      const stored = await snapshot();
      cases.push({ name, description: desc, stored, dates: last, review: await safe(() => buildWeekReview(last)) });
    };
    const plan = (d, type, details = {}) => put(`weekplan:${d}:am`, { type, details });
    await one('empty week', 'Nothing planned, nothing logged', async () => {});
    await one('all done', 'Three lifts and two runs planned, all logged', async () => {
      for (const i of [0, 2, 4]) { await plan(last[i], 'strength'); await put(`training:${last[i]}:a`, { date: last[i], type: 'strength', exercises: [], totalVolume: 0, timestamp: 1 }); }
      for (const i of [1, 5]) { await plan(last[i], 'run', { runType: 'easy' }); await put(`training:${last[i]}:b`, { date: last[i], type: 'run', runType: 'easy', distanceKm: 6, durationMin: 36, timestamp: 1 }); }
    });
    await one('some missed', 'Four planned, two done, one extra session', async () => {
      for (const i of [0, 2, 4, 6]) await plan(last[i], i === 6 ? 'run' : 'strength', i === 6 ? { runType: 'long' } : {});
      await put(`training:${last[0]}:a`, { date: last[0], type: 'strength', exercises: [], totalVolume: 0, timestamp: 1 });
      await put(`training:${last[4]}:a`, { date: last[4], type: 'strength', exercises: [], totalVolume: 0, timestamp: 1 });
      await put(`training:${last[3]}:x`, { date: last[3], type: 'run', runType: 'easy', distanceKm: 5, durationMin: 30, timestamp: 1 });
    });
    await one('wrong type', 'A run logged on a lifting day', async () => {
      await plan(last[1], 'strength');
      await put(`training:${last[1]}:x`, { date: last[1], type: 'run', runType: 'easy', distanceKm: 5, durationMin: 30, timestamp: 1 });
    });
    await one('lifter history', 'Last week of the eight-week lifter, no plan stored', async () => { await seedLifter(); });
    out.review = { description: 'buildWeekReview(last week\'s dates); weekReviewDates() on the frozen day', today: todayStr, weekReviewDates: weekReviewDates(), cases };
  }

  await wipe();
  return out;
})()
