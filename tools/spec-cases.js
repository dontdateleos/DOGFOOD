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
    /* And the app's in-memory caches, so no case reads what the one before it left behind
       (the form-level cache, for one, is keyed without the morning entries' Health heart rate). */
    try { invalidateTrainingSessions(); } catch (e) {}
    try { invalidateSignalWindows(); } catch (e) {}
    try { _formLevelCache.clear(); _tissueMemo.clear(); } catch (e) {}
    try { _weekPerfCache = null; _drainCache = null; } catch (e) {}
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

  /* =============== PLAN GENERATION: THE BRANCHES THE PLAIN CASES NEVER REACH ===============
     Same recording as `plan`, plus `call`: how many weeks generateMultiWeekProgram was asked
     for (more than two only where the branch needs a later week). Each description ends with
     what was checked to show the case reaches its branch. */
  {
    const cases = [];
    const gen = async (name, desc, seed, numWeeks = 2) => {
      await wipe(); await seed();
      const stored = await snapshot();
      const weeks = await safe(() => generateMultiWeekProgram(numWeeks, 'auto', { includeStrength: true, includeMobility: true, includeRunning: true }));
      const dates = []; for (let w = 0; w < numWeeks; w++) dates.push(...getWeekDatesForOffset(w));
      cases.push({ name, description: desc, call: { numWeeks, splitOverride: 'auto', options: { includeStrength: true, includeMobility: true, includeRunning: true } }, stored,
        weeks: Array.isArray(weeks) ? weeks.map(w => ({ weekNum: w.weekNum, isDeload: w.isDeload, blockPhase: w.blockPhase, weekStart: w.weekStart, result: w.result })) : weeks, plan: await readPlan(dates) });
    };
    const str = [{ type: 'strength', detail: 'Stronger' }];
    const hyp = [{ type: 'hypertrophy', detail: 'Bigger' }];
    const five = ['Mon', 'Tue', 'Thu', 'Fri', 'Sat'];
    const four = ['Tue', 'Thu', 'Sat', 'Sun'];
    /* Choosing a block type in Training Setup: it holds for the block it was chosen in. */
    const blockOverride = async type => { const { n } = await blockOrdinal(getWeekDatesForOffset(0)[0]); await put('settings:blockTypeOverride', { type, block: n }); };
    /* Sixteen weeks of four lifting days (enough weeks to count as intermediate, and to have
       finished blocks behind it), the tags and the logged effort chosen by the case. */
    const seedLongLifter = async (weeks, opt = {}) => {
      const tags = opt.tags || ['upper', 'lower', 'upper', 'lower'];
      const eff = opt.effort ? { effort: { level: opt.effort } } : {};
      for (let w = weeks - 1; w >= 0; w--) {
        const base = w * 7 + 1, k = weeks - 1 - w;
        const days = [base + 6, base + 5, base + 3, base + 2];
        for (let j = 0; j < 4; j++) {
          const t = tags[j];
          const ex = t === 'lower' ? [strengthEx('Back Squat', 'quads_knees', 4, 5, 80 + 2.5 * k, eff), strengthEx('Romanian Deadlift', 'hamstrings', 3, 8, 60 + 2.5 * Math.floor(k / 2), eff)]
            : [strengthEx('Bench Press', 'chest', 4, 6, 60 + 1.25 * k, eff), strengthEx('Barbell Row', 'thoracic', 4, 8, 50 + 1.25 * k, eff)];
          await logStrength(days[j], t, ex, 'L' + j + '_');
        }
      }
    };
    /* Mornings that slide as the weeks go on: shorter sleep, lower HRV, higher resting HR. */
    const seedSlidingMornings = async (days, seed) => {
      const R = rng(seed);
      for (let i = days - 1; i >= 0; i--) {
        const n = () => R() - 0.5, t = (days - 1 - i) / days;
        await put(`entry:${ago(i)}`, { date: ago(i), durationHrs: r1(8.3 - 2.6 * t + n() * 0.4), wakeTimeOura: Math.round(10 + 50 * t + n() * 8),
          hrvOura: Math.round(72 - 36 * t + n() * 4), restingHR: Math.round(48 + 14 * t + n() * 2), respiratoryRate: r1(14.2 + n() * 0.4) });
      }
    };
    const knee = { id: '1781000000000', part: 'left knee', type: 'general', date: ago(5), initialSeverity: 4, movement: 'squat', irritability: 'moderate', halfLife: 45, notes: '', resolved: false };
    const shoulder = { id: '1781100000000', part: 'right shoulder', type: 'sprain_strain', date: ago(3), initialSeverity: 7, movement: 'push', irritability: 'high', halfLife: 30, notes: '', resolved: false };

    await gen('knee and shoulder injuries', 'Strength 3x60 new, a mild knee (4, moderate: lighter) and a bad shoulder (7, high: swap). Reached: squats flagged injuryLighter, no pressing at all', async () => {
      await setup({}); await goals(str); await put(`injury:${knee.id}`, knee); await put(`injury:${shoulder.id}`, shoulder); });
    await gen('tennis in season', 'Strength, four days, tennis on (in season, match Saturday, practice Tuesday). Reached: tennis sport days placed, in-season block, lifts capped at two', async () => {
      await setup({ availableDays: ['Mon', 'Wed', 'Fri', 'Sat'] }); await goals(str); await put('settings:sports', { tennis: { on: true, season: 'in', gameDays: ['Sat'], days: ['Tue'] } }); });
    await gen('engine block', 'Strength, five days, Engine block chosen. Reached: a metcon day each week and a finisher on every lift day', async () => {
      await setup({ availableDays: five }); await goals(str); await blockOverride('engine'); });
    await gen('benchmark due', 'Strength, five days, after eight weeks of lifting. Reached: a benchmark metcon placed on the last free day of week two', async () => {
      await setup({ availableDays: five }); await goals(str); await seedLifter(); await seedMornings(56, 11); });
    await gen('benchmark overdue, results logged', 'As above, with three Round Standard results, the last 50 days ago. Reached: condresult read, the next benchmark key rotates and it is overdue', async () => {
      await setup({ availableDays: five }); await goals(str); await seedLifter(); await seedMornings(56, 11);
      for (const [d, score] of [[120, '6 rounds'], [92, '7 rounds'], [50, '7 rounds']])
        await put(`condresult:${ago(d)}:metcon_023`, { date: ago(d), key: 'metcon_023', kind: 'm', bm: true, score, rpe: 8, at: 1780000000000 - d * 864e5 }); });
    await gen('finishers on', 'Strength 3x60 new with finishers left on. Reached: a finisher on every lift day', async () => {
      await setup({ finishers: true }); await goals(str); });
    await gen('finisher eased before a hard day', 'Strength and running, seven days, finishers on, after eight weeks of both. Reached: a benchmark day after a finisher, so the finisher is eased to a low-cost one (condEased 1 in week two)', async () => {
      await setup({ availableDays: ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'], finishers: true });
      await goals([{ type: 'strength', detail: 'Stronger' }, { type: 'running', detail: 'Run' }]); await seedRunner(); await seedLifter(); });
    await gen('supersets and drop sets', 'Muscle 3x60 new with supersets and drop sets on. Reached: supersetPairs and dropSetCount above zero', async () => {
      await setup({ useSupersets: true, useDropSets: true }); await goals(hyp); });
    await gen('upper/lower habit', 'Muscle goal, five days, sixteen weeks of upper/lower lifting. Reached: upper_lower split; week one is the deload ending a block', async () => {
      await setup({ availableDays: five }); await goals(hyp); await seedLongLifter(16); });
    await gen('push/pull/legs habit', 'Muscle goal, six days, eight weeks of push/pull/legs. Reached: ppl split (push, pull, legs tags), and a benchmark in week two', async () => {
      await setup({ availableDays: ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'] }); await goals(hyp); await seedLifter(); await seedMornings(56, 11); });
    await gen('goal names the squat', 'Strength goal naming Back Squat, 120 kg by October, no history. Reached: Back Squat marked goalNamed (a strength block, so no demand pressure)', async () => {
      await setup({}); await goals([{ type: 'strength', role: 'main', detail: '', targetExercise: 'Back Squat', targetWeight: 120, targetDistance: null, targetTime: null, targetDate: '2026-10-01', isMaintenance: false }]); });
    await gen('muscle goal names the bench', 'Muscle goal naming Bench Press, 120 kg by September, five days, after eight weeks of lifting (bench near 79 kg). Reached: strength demand pressure (about 11.6) turns the last focus to strength, against all hypertrophy without the target', async () => {
      await setup({ availableDays: five }); await goals([{ type: 'hypertrophy', role: 'main', detail: '', targetExercise: 'Bench Press', targetWeight: 120, targetDistance: null, targetTime: null, targetDate: '2026-09-01', isMaintenance: false }]); await seedLifter(); await seedMornings(56, 11); });
    await gen('pull-up skill goal', 'Strength 3x60 new with a pull-up skill goal at Negatives. Reached: Pull-up: Negatives placed as isSkillWork', async () => {
      await setup({}); await put('goals:' + todayStr, { date: todayStr, list: str, skillGoals: [{ category: 'exercise', skill: 'pullup', levelIndex: 3, isMaintenance: false }] }); });
    await gen('priority muscles', 'Muscle 3x60 new with side delts and biceps as priority muscles. Reached: accessories differ from the same case without them', async () => {
      await setup({}); await goals(hyp); await put('settings:priorityMuscles', ['side_delts', 'biceps']); });
    await gen('mobility assessment', 'Strength 3x60 new with a mobility assessment on file (ankles 1, hips 2). Reached: scores read; the cool-downs differ from the same case without it', async () => {
      await setup({}); await goals(str); await put('settings:mobilityAssessment', { scores: { ankles: 1, hips: 2, shoulders: 3, hamstrings: 2, spine: 4 }, lastUpdated: ago(10), scaleVersion: 2 }); });
    await gen('logged mobility skill work', 'Strength 3x60 with a deep squat goal and four weeks of logged deep squat holds. Reached: isTestReady true from the logged sessions, so a readiness test lands in the cool-downs', async () => {
      await setup({}); await put('goals:' + todayStr, { date: todayStr, list: str, skillGoals: [{ category: 'mobility', skill: 'deepsquat', levelIndex: 0, isMaintenance: false }] });
      for (let d = 27; d >= 1; d -= 2) await put(`training:${ago(d)}:m${d}`, { date: ago(d), slot: 'pm', type: 'mobility', timestamp: Date.now() - d * 864e5,
        stretches: [{ name: 'Ankle mobility + assisted hold', sets: 3, holdSeconds: 60, area: 'ankles', skill: 'deepsquat', levelIndex: 0, isReadinessTest: false, perSide: false }], totalHoldSeconds: 180 }); });
    await gen('5K race', 'Running goal: 5 km race on Saturday week two, after eight weeks of runs. Reached: race placed on its day (runType race), race week shaped', async () => {
      await setup({ availableDays: four }); await goals([{ type: 'running', detail: '5K', targetDistance: 5, targetTime: 28, targetDate: '2026-06-27' }]); await seedRunner(); });
    await gen('marathon in the taper', 'Running goal: marathon on Sunday week two, so week one is taper and week two race week. Reached: taper volumes and the race on 2026-06-28', async () => {
      await setup({ availableDays: four }); await goals([{ type: 'running', detail: 'Marathon', targetDistance: 42.2, targetDate: '2026-06-28' }]); await seedRunner(); });
    await gen('marathon months away', 'Running goal: marathon in November, outside the taper. Reached: a race goal with no taper week', async () => {
      await setup({ availableDays: four }); await goals([{ type: 'running', detail: 'Marathon', targetDistance: 42.2, targetDate: '2026-11-15' }]); await seedRunner(); });
    await gen('running starting point', 'Running goal, no runs logged, starting point given (longest 8 km, 3 a week). Reached: distance runs instead of the walk-run level 1 the same case gets without it', async () => {
      await setup({ availableDays: ['Tue', 'Thu', 'Sat'] }); await goals([{ type: 'running', detail: 'Run' }]); await put('settings:runStartingPoint', { longestKm: 8, perWeek: 3, date: ago(20) }); });
    await gen('near failure, no mornings', 'Muscle goal, four days, sixteen weeks with every set near failure, no mornings. Reached: block progression grind share above half; tolerance unknown so the factor holds at 1', async () => {
      await setup({ availableDays: ['Mon', 'Tue', 'Thu', 'Fri'] }); await goals(hyp); await seedLongLifter(16, { effort: 'near_failure', tags: ['full_body', 'full_body', 'full_body', 'full_body'] }); });
    await gen('near failure, recovery sliding', 'As above, with mornings that worsen as volume climbs. Reached: computeTrainingTolerance flagged, block progression factor 0.9', async () => {
      await setup({ availableDays: ['Mon', 'Tue', 'Thu', 'Fri'] }); await goals(hyp); await seedLongLifter(16, { effort: 'near_failure', tags: ['full_body', 'full_body', 'full_body', 'full_body'] }); await seedSlidingMornings(112, 21); });
    await gen('power block', 'Strength 3x60 new, Power block chosen. Reached: power leads (isPowerLead) on lift days', async () => {
      await setup({}); await goals(str); await blockOverride('power'); });
    await gen('power block, upper/lower', 'Strength, five days, sixteen weeks of upper/lower: the goal\'s own sequence reaches Power. Reached: power block and upper_lower split together', async () => {
      await setup({ availableDays: five }); await goals(str); await seedLongLifter(16); });
    await gen('learned swaps', 'Strength 3x60 new; Barbell Row swapped for Seated Cable Row twice (learned), Back Squat for Leg Press once (not yet). Reached: rows swappedFrom Barbell Row, squats kept', async () => {
      await setup({}); await goals(str); await put('settings:exerciseSwaps', { 'barbell row': { from: 'Barbell Row', to: 'Seated Cable Row', count: 2, at: 1780000000000 }, 'back squat': { from: 'Back Squat', to: 'Leg Press', count: 1, at: 1780000000000 } }); });
    await gen('six weeks from new', 'Strength 3x60 new, six weeks generated. Reached: the block\'s deload week (week five of five) and the first week of the next block', async () => {
      await setup({}); await goals(str); }, 6);
    out.planBranches = { description: 'generateMultiWeekProgram(call.numWeeks, "auto", all on) on histories that reach the branches the plain plan cases never do: what each week returns and every weekplan block it writes', cases };
  }

  /* =============== WARM-UP AND COOL-DOWN: INJURIES, PINS, THE LEDGER, OPENERS =============== */
  {
    const cases = [];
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
      if (block.plan && block.plan.type === 'strength') await put(`planned_session:${todayStr}`, { date: todayStr, exercises: block.plan.details.exercises, workoutTag: block.plan.details.workoutTag });
      const stored = await snapshot();
      todaySessionType = type;
      for (const id of ['warmupCards', 'mobilityCards']) { const el = document.getElementById(id); if (el) el.innerHTML = ''; }
      /* The opener's ramp reads the injury flags the last getInjuryMovementFlags() call left
         behind (INJURY_FLAGS_CACHE), not storage. Refreshed here so they match this case's
         injuries rather than whatever ran before. */
      await getInjuryMovementFlags();
      const areas = await safe(() => computeWarmupAreas());
      await safe(() => generateWarmup());
      await safe(() => generateMobility());
      cases.push({ name, description: desc, stored, sessionType: type, plan: block.plan || null, sessionLength: block.len || '60',
        areas: areas && !areas.threw ? { ordered: areas.ordered, priority: areas.priority, pinnedAreas: areas.pinnedAreas, mustKeep: areas.mustKeep, opener: areas.opener, loadFlagged: areas.loadFlagged, runFlagged: areas.runFlagged, injuryByArea: areas.injuryByArea, openerIsPower: areas.openerIsPower } : areas,
        plannedCooldown: await safe(() => plannedCooldownStretches()),
        weekStretchLedger: await safe(() => loadWeekStretchLedger(getWeekDates())),
        warmup: drills('warmupCards'),
        cooldown: drills('mobilityCards') });
    };
    const lib = (name, sets, reps, extra = {}) => {
      const id = Object.keys(EXERCISE_LIBRARY).sort().find(i => EXERCISE_LIBRARY[i].name === name);
      const e = id ? EXERCISE_LIBRARY[id] : {};
      return { exerciseId: id || null, name, area: e.area || null, secondaryArea: e.secondaryArea || null, movement: e.movement || null, sets, reps, ...extra };
    };
    const legs = { type: 'strength', details: { plannedFocus: 'strength', workoutTag: 'legs', exercises: [lib('Back Squat', 4, 5, { repLow: 3, repHigh: 6 }), lib('Romanian Deadlift', 3, 8), lib('Walking Lunge', 3, 10)] } };
    const push = { type: 'strength', details: { plannedFocus: 'hypertrophy', workoutTag: 'push', exercises: [lib('Bench Press', 4, 6), lib('Overhead Press', 3, 8), lib('Lateral Raise', 3, 15)] } };
    /* Six weeks of squats logged with their library id, so the opener has a working weight. */
    const squatHistory = async () => {
      const id = lib('Back Squat').exerciseId;
      for (let w = 5; w >= 0; w--) for (const d of [w * 7 + 2, w * 7 + 5])
        await logStrength(d, 'legs', [strengthEx('Back Squat', 'quads_knees', 4, 5, 100 + 2.5 * (5 - w), { exerciseId: id, secondaryArea: 'hips', movement: 'squat' })], 'q');
    };
    const knee = { id: '1781000000000', part: 'left knee', type: 'general', date: ago(5), initialSeverity: 4, movement: 'squat', irritability: 'moderate', halfLife: 45, notes: '', resolved: false };
    const shoulder = { id: '1781100000000', part: 'right shoulder', type: 'sprain_strain', date: ago(3), initialSeverity: 7, movement: 'push', irritability: 'high', halfLife: 30, notes: '', resolved: false };
    const week = getWeekDates();

    await one('squat ramp from history', 'Leg day after six weeks of squats logged with their id. Reached: the ramp names kilos from the working weight', 'strength', { plan: legs }, squatHistory);
    await one('legs, knee injury', 'Same, with a mild knee injury (4, moderate). Reached: knees in injuryByArea and kept; the ramp is the lighter one', 'strength', { plan: legs }, async () => {
      await squatHistory(); await put(`injury:${knee.id}`, knee); });
    await one('push, bad shoulder', 'Push day with a bad shoulder (7, high). Reached: shoulders an injury area, no jumps or loaded range for it', 'strength', { plan: push, len: '45' }, async () => {
      await put(`injury:${shoulder.id}`, shoulder); });
    await one('easy run, knee injury', 'Easy 6 km run with the knee injury. Reached: the run warm-up adapts around the knee', 'run', { plan: { type: 'run', details: { runType: 'easy', distanceKm: 6 } } }, async () => {
      await put(`injury:${knee.id}`, knee); });
    await one('pinned areas', 'Leg day with thoracic and wrists pinned for today. Reached: pinnedAreas, both kept with priority 5', 'strength', { plan: legs }, async () => {
      await put(`mobilityPin:${todayStr}`, { date: todayStr, areas: ['thoracic', 'wrists'] }); });
    await one('stretch ledger', 'Push day midweek: Monday and Tuesday mobility logged (a session and cool-down logs), a planned block on Friday. Reached: a non-empty weekly ledger steers the drills', 'strength', { plan: push }, async () => {
      await put(`training:${week[0]}:mob`, { date: week[0], slot: 'pm', type: 'mobility', timestamp: Date.now() - 2 * 864e5,
        stretches: [{ name: 'Couch stretch', sets: 2, holdSeconds: 60, area: 'hips', perSide: true, isReadinessTest: false }, { name: 'Pigeon', sets: 2, holdSeconds: 90, area: 'glutes', perSide: true, isReadinessTest: false }], totalHoldSeconds: 600 });
      await put(`postMobilityLog:${week[0]}`, { date: week[0], areas: ['chest', 'shoulders'], secondsByArea: { chest: 420, shoulders: 660 } });
      await put(`postMobilityLog:${week[1]}`, { date: week[1], areas: ['hamstrings'], secondsByArea: { hamstrings: 300 } });
      await put(`warmupLog:${week[1]}`, { date: week[1], areas: ['ankles'], secondsByArea: { ankles: 0 } });
      await put(`stretchLedger:${week[4]}`, { date: week[4], secondsByArea: { thoracic: 240, chest: 180 } }); });
    await one('power opener, loaded', 'Power Clean (barbell, with its id) leads a leg day, after logged cleans. Reached: openerIsPower; the barbell ramp sentence', 'strength', { plan: { type: 'strength', details: { plannedFocus: 'power', workoutTag: 'legs', exercises: [lib('Power Clean', 5, 3, { isPowerLead: true }), lib('Back Squat', 4, 5), lib('Romanian Deadlift', 3, 8)] } } }, async () => {
      const id = lib('Power Clean').exerciseId;
      for (const d of [2, 5, 9, 12]) await logStrength(d, 'legs', [strengthEx('Power Clean', 'hips', 5, 3, 60, { exerciseId: id, movement: 'hinge' })], 'pc'); });
    await one('power opener, jump', 'Box Jump leads a leg day. Reached: openerIsPower, unloaded: the build-into sentence, ankles and calves seeded', 'strength', { plan: { type: 'strength', details: { plannedFocus: 'power', workoutTag: 'legs', exercises: [lib('Box Jump', 4, 3, { isPowerLead: true }), lib('Back Squat', 4, 5), lib('Romanian Deadlift', 3, 8)] } } });
    await one('power opener typed, no id', 'Power Clean typed in by name, no exerciseId. Reached: the library guess by name decides it is loaded power', 'strength', { plan: { type: 'strength', details: { plannedFocus: 'power', workoutTag: 'legs', exercises: [{ name: 'Power Clean', exerciseId: null, sets: 5, reps: 3 }, lib('Back Squat', 4, 5)] } } });
    todaySessionType = 'strength';
    out.warmupBranches = { description: 'As `warmup`, on histories with an active injury, a pinned area, a weekly stretch ledger and loaded or unloaded openers; weekStretchLedger is loadWeekStretchLedger(this week) as the drills saw it', cases };
  }

  /* =============== LOAD AND CHARGE: HEALTH, FINISHERS, WEIGH-INS, START TIMES, INJURY =============== */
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
    const patchEntry = async (d, f) => { let e = { date: d }; try { e = JSON.parse((await window.storage.get(`entry:${d}`)).value); } catch (x) {} await put(`entry:${d}`, f(e)); };
    const iso = (d, hhmm) => `${d}T${hhmm}:00+10:00`;
    const sessionsOf = async type => { const res = await window.storage.list('training:'); const out = [];
      for (const k of [...res.keys].sort()) { const v = JSON.parse((await window.storage.get(k)).value); if (!type || v.type === type) out.push([k, v]); } return out; };

    await one('runner with Health heart rate', 'Runner and mornings; each logged run also on that morning as a Health run with heart rate, and six runs only Health saw. Reached: Health-only runs counted, speed per heartbeat, train hour from the runs\' start times', async () => {
      await seedRunner(); await seedMornings(56, 12);
      const R = rng(31);
      for (const [, s] of await sessionsOf('run')) await patchEntry(s.date, e => ({ ...e, appleRuns: [{ start: iso(s.date, '06:1' + Math.floor(R() * 10)), durationMin: s.durationMin, distanceKm: s.distanceKm, avgHR: Math.round(142 + R() * 14), source: 'Garmin' }] }));
      for (const d of [3, 10, 17, 24, 31, 38]) await patchEntry(ago(d), e => ({ ...e, appleRuns: [{ start: iso(ago(d), '17:45'), durationMin: 32, distanceKm: 5.4, avgHR: Math.round(138 + R() * 8), source: 'Apple Watch' }] }));
    }, [todayStr, ago(7)]);
    await one('lifter with outside workouts', 'Lifter and mornings, plus rides and classes Health recorded (heart rate, one without), one overlapping a logged lift. Reached: outside workouts as their own load, max HR from workouts, the duplicate dropped', async () => {
      await seedLifter(); await seedMornings(56, 11);
      const lifts = await sessionsOf('strength');
      const [k0, s0] = lifts[lifts.length - 1];
      s0.startedAt = Date.parse(iso(s0.date, '06:30')); s0.timestamp = Date.parse(iso(s0.date, '07:25')); s0.durationMin = 55; await put(k0, s0);
      await patchEntry(s0.date, e => ({ ...e, appleWorkouts: [{ start: iso(s0.date, '06:32'), end: iso(s0.date, '07:24'), durationMin: 52, kind: 'strength', avgHR: 118, maxHR: 162 }] }));
      for (const d of [1, 4, 8, 11, 15, 18, 22, 25, 29]) await patchEntry(ago(d), e => ({ ...e, appleWorkouts: [{ start: iso(ago(d), '17:30'), end: iso(ago(d), '18:30'), durationMin: 60, kind: d % 2 ? 'cycle' : 'conditioning', avgHR: 128 + (d % 5) * 3, maxHR: 176 + (d % 3) }] }));
      await patchEntry(ago(6), e => ({ ...e, appleWorkouts: [{ start: iso(ago(6), '12:00'), durationMin: 40, kind: 'walk' }, { start: iso(ago(6), '18:00'), durationMin: 45, kind: 'sport' }] }));
    }, [todayStr, ago(7)]);
    await one('lifter with logged finishers', 'Lifter and mornings, a finisher logged yesterday and a benchmark today. Reached: condresult costs added to the load and to Charge', async () => {
      await seedLifter(); await seedMornings(56, 11);
      await put(`condresult:${ago(1)}:finisher_002`, { date: ago(1), key: 'finisher_002', kind: 'f', bm: false, score: 'Done', rpe: 9, at: 1781500000000 });
      await put(`condresult:${todayStr}:metcon_023`, { date: todayStr, key: 'metcon_023', kind: 'm', bm: true, score: '7 rounds', rpe: 8, at: 1781600000000 });
    });
    await one('lifter with weigh-ins, light today', 'Lifter with pull-ups and push-ups (bodyweight), mornings and a daily weigh-in; this morning 2% under trend. Reached: bodyweight trend in the load and the hydration channel', async () => {
      await seedLifter(); await seedMornings(56, 11);
      for (const [k, s] of await sessionsOf('strength')) { s.exercises.push(strengthEx('Pull-up', 'thoracic', 3, 8, 0), strengthEx('Push-up', 'chest', 3, 15, 0)); await put(k, s); }
      const R = rng(41);
      for (let i = 40; i >= 1; i--) await put(`bodymetrics:${ago(i)}`, { date: ago(i), weight: r1(78.4 - i * 0.01 + (R() - 0.5) * 0.4), source: 'Apple Health' });
      await put(`bodymetrics:${todayStr}`, { date: todayStr, weight: 76.6, source: 'Apple Health' });
    }, [todayStr, ago(7)]);
    const wakeClocks = async () => { for (let i = 55; i >= 0; i--) await patchEntry(ago(i), e => ({ ...e, wakeClock: `05:${String(30 + (i * 7) % 20).padStart(2, '0')}` })); };
    await one('lifter, wake times only', 'Lifter and mornings with a wake time each morning, no session start times: the baseline for the next case', async () => {
      await seedLifter(); await seedMornings(56, 11); await wakeClocks(); });
    await one('lifter with start times', 'As above, every session with startedAt 06:10 Brisbane, soon after waking. Reached: the train hour habit from start times, so hours-since-waking costs (readiness under the case above)', async () => {
      await seedLifter(); await seedMornings(56, 11); await wakeClocks();
      for (const [k, s] of await sessionsOf('strength')) { s.startedAt = Date.parse(iso(s.date, '06:10')); s.durationMin = 55; await put(k, s); }
    });
    await one('lifter with a bad injury', 'Lifter and mornings with an active shoulder injury at 7. Reached: the injury gate on readiness', async () => {
      await seedLifter(); await seedMornings(56, 11);
      await put('injury:1781100000000', { id: '1781100000000', part: 'right shoulder', type: 'sprain_strain', date: ago(3), initialSeverity: 7, movement: 'push', irritability: 'high', halfLife: 30, notes: '', resolved: false });
    });
    out.loadBranches = { description: 'As `load`: computeLoad(date), then computeSystemicReadiness(today) and computeCharge, on histories with Health runs and workouts, logged finishers, weigh-ins, session start times and an active injury', cases };
  }

  /* =============== WEEKLY REVIEW: STRETCH LEDGER, SKILLS, THE DELOAD SIGNAL =============== */
  {
    const cases = [];
    const last = getWeekDatesForOffset(-1);
    const one = async (name, desc, seed) => {
      await wipe(); await seed();
      const stored = await snapshot();
      cases.push({ name, description: desc, stored, dates: last, review: await safe(() => buildWeekReview(last)),
        blockPosition: await safe(() => getBlockPosition(todayStr)) });
    };
    const mob = (d, id, stretches) => put(`training:${d}:${id}`, { date: d, slot: 'pm', type: 'mobility', timestamp: 1, stretches,
      totalHoldSeconds: stretches.reduce((a, s) => a + (s.holdSeconds || 0) * (s.sets || 1), 0) });
    const hold = (name, area, sets, holdSeconds, extra = {}) => ({ name, area, sets, holdSeconds, perSide: false, isReadinessTest: false, ...extra });
    /* Main lifts logged twice a week inside a manual six-week block that began four weeks
       before this one; `flat` holds the last weeks at one weight. */
    const blockLifts = async (flat) => {
      await put('settings:blockConfig', { length: 6, anchor: shiftDateStr(getWeekDatesForOffset(0)[0], -28), blockIndex: 0, auto: false, lengths: [], early: {} });
      const ids = { 'Back Squat': 'quads_knees', 'Bench Press': 'chest', 'Deadlift': 'hamstrings' };
      for (let d = 30; d >= 1; d--) {
        if (![0, 3].includes((30 - d) % 7)) continue;
        const k = Math.floor((30 - d) / 3.5);
        const kg = (base, step) => base + step * (flat ? Math.min(k, 3) : k) - (flat && k > 5 ? 2.5 : 0);
        await logStrength(d, 'full_body', [strengthEx('Back Squat', ids['Back Squat'], 4, 5, kg(100, 2.5)), strengthEx('Bench Press', ids['Bench Press'], 4, 5, kg(70, 1.25)), strengthEx('Deadlift', ids['Deadlift'], 3, 5, kg(130, 2.5))], 'b');
      }
    };

    await one('stretch ledger', 'Last week: three mobility sessions, cool-down and warm-up logs. Reached: stretchTotal, areas touched, two areas at the 600 s target', async () => {
      await mob(last[0], 'm', [hold('Couch stretch', 'hips', 3, 60, { perSide: true }), hold('Pigeon', 'glutes', 2, 90, { perSide: true })]);
      await mob(last[2], 'm', [hold('Doorway pec stretch', 'chest', 3, 45), hold('Thread the needle', 'thoracic', 2, 30, { perSide: true })]);
      await mob(last[5], 'm', [hold('Couch stretch', 'hips', 2, 60, { perSide: true }), hold('Pancake', 'adductors', 3, 40, { reps: null })]);
      await put(`postMobilityLog:${last[1]}`, { date: last[1], areas: ['hamstrings', 'chest'], secondsByArea: { hamstrings: 360, chest: 300 } });
      await put(`postMobilityLog:${last[4]}`, { date: last[4], areas: ['hamstrings'], secondsByArea: { hamstrings: 300 } });
      await put(`warmupLog:${last[3]}`, { date: last[3], areas: ['ankles', 'hips'], secondsByArea: { ankles: 0, hips: 0 } });
      await put(`stretchLedger:${last[6]}`, { date: last[6], secondsByArea: { calves: 400 } });
    });
    await one('skills', 'Pull-up at Negatives with six sessions on target, push-up not logged yet, deep squat with four weeks of holds, middle split at its top level, one held on maintenance. Reached: advance, not-logged hold, mobility dose and test, top', async () => {
      await put('goals:' + todayStr, { date: todayStr, list: [{ type: 'strength', detail: 'Stronger' }], skillGoals: [
        { category: 'exercise', skill: 'pullup', levelIndex: 3, isMaintenance: false },
        { category: 'exercise', skill: 'pushup', levelIndex: 1, isMaintenance: false },
        { category: 'exercise', skill: 'dip', levelIndex: 2, isMaintenance: true },
        { category: 'mobility', skill: 'deepsquat', levelIndex: 0, isMaintenance: false },
        { category: 'mobility', skill: 'middlesplit', levelIndex: PROGRESSION_TREES.mobility.middlesplit.levels.length - 1, isMaintenance: false }] });
      for (const d of [2, 5, 9, 12, 16, 19]) await logStrength(d, 'full_body', [strengthEx('Pull-up: Negatives', 'thoracic', 3, 5, 0), strengthEx('Back Squat', 'quads_knees', 4, 5, 90)], 'sk');
      for (let d = 27; d >= 1; d -= 2) await mob(ago(d), 'ds', [hold('Ankle mobility + assisted hold', 'ankles', 3, 60, { skill: 'deepsquat', levelIndex: 0 })]);
    });
    await one('main lifts stalled', 'A manual six-week block in its fifth week; squat, bench and deadlift flat for the last sessions. Reached: checkDeloadSignal strong from liftStallReport', async () => { await blockLifts(true); });
    await one('main lifts moving', 'The same block with every lift still climbing. Reached: liftStallReport with readings and no trigger, so no deload', async () => { await blockLifts(false); });
    await one('two goals flat', 'The same manual block; a squat goal and a 10 km goal, squat held at 100 kg and runs at 10 km for five weeks, one main lift so no stall trigger. Reached: classifyGoalAdaptation plateauing on both, a moderate deload signal', async () => {
      await put('settings:blockConfig', { length: 6, anchor: shiftDateStr(getWeekDatesForOffset(0)[0], -28), blockIndex: 0, auto: false, lengths: [], early: {} });
      await goals([{ type: 'strength', detail: 'Squat 140', targetExercise: 'Back Squat', targetWeight: 140, targetDate: '2026-12-01' }, { type: 'running', detail: '10K', targetDistance: 10, targetDate: '2026-11-01' }]);
      for (let d = 34; d >= 1; d -= 3) { await logStrength(d, 'legs', [strengthEx('Back Squat', 'quads_knees', 4, 5, 100), strengthEx('Leg Curl', 'hamstrings', 3, 10, 40)], 'g'); await logRun(d + 1, 'easy', 10, 58); }
    });
    out.reviewBranches = { description: 'As `review`: buildWeekReview(last week\'s dates), on histories that fill its stretch ledger, skills and deload signal; blockPosition is getBlockPosition(today)', cases };
  }

  /* =============== THE SCORE'S LEARNING: WEIGHTS, CALIBRATION, DRAIN, PERFORMANCE =============== */
  {
    const cases = [];
    /* Twelve weeks of mornings; lifts three days a week whose weights follow that morning's sleep and
       resting HR, so the score learns its weights and a calibration (per10, r). Six of those days had a
       second session six hours later that went worse: learnedDrainFactor learns from those. */
    const seedLearner = async (seed) => {
      await seedMornings(84, seed);
      const R = rng(seed + 100);
      for (let d = 83; d >= 1; d--) {
        if (![1, 3, 5].includes(d % 7)) continue;
        const e = JSON.parse((await window.storage.get(`entry:${ago(d)}`)).value);
        const f = 1 + 0.05 * (e.durationHrs - 7.4) - 0.04 * (e.restingHR - 52) / 3 + (R() - 0.5) * 0.02;
        const k = (83 - d) / 7;
        const w = x => Math.round(x * f * 2) / 2;
        await logStrength(d, 'full_body', [strengthEx('Back Squat', 'quads_knees', 4, 5, w(90 + 1.5 * k)), strengthEx('Bench Press', 'chest', 4, 6, w(70 + k))]);
        if (d % 14 === 1 || d % 14 === 3) {
          await put(`training:${ago(d)}:b${d}`, { date: ago(d), type: 'strength', timestamp: Date.now() - d * 864e5 + 6 * 36e5, workoutTag: 'full_body',
            exercises: [strengthEx('Overhead Press', 'front_delts', 3, 8, w(40 + 0.5 * k) - 2.5), strengthEx('Barbell Row', 'thoracic', 3, 8, w(60 + k) - 2.5)], totalVolume: 1 });
        }
      }
    };
    const one = async (name, desc, seed) => {
      await wipe(); await seed();
      const stored = await snapshot();
      const sr = await safe(() => computeSystemicReadiness(todayStr));
      const live = await computeSystemicReadiness(todayStr);
      const L = await learnWeights(todayStr);
      const drainFactor = await safe(() => learnedDrainFactor(live));
      const charge = await safe(() => live && live.available ? computeCharge(live) : null);
      const sessions = (await getAllTrainingSessions()).filter(sn => sn.type === 'strength' || sn.type === 'run');
      const twoDays = [...new Set(sessions.map(sn => sn.date))].filter(d => sessions.filter(sn => sn.date === d).length >= 2).sort();
      const performance = {};
      for (const d of twoDays) performance[d] = await safe(() => sessionPerformance(d));
      const weekPerformance = await safe(() => performanceForDates(getWeekDates()));
      await renderLearnedWeights();
      const sample = SCORE_SAMPLES.length ? clean(SCORE_SAMPLES[SCORE_SAMPLES.length - 1]) : null;
      if (sample) { delete sample.at; delete sample.load; }
      const c = _learnedCache && _learnedCache.date === todayStr ? _learnedCache : null;
      cases.push({ name, description: desc, stored,
        readiness: sr && !sr.threw ? { available: sr.available, shown: sr.shown, percentile: sr.percentile, learnedCalib: sr.learned ? sr.learned.calib : null } : sr,
        learned: L ? { n: L.n, weights: L.weights, calib: L.calib } : { n: c && c.n != null ? c.n : 0 },
        drainFactor, charge, performance, weekPerformance, sample,
        weightsText: (document.getElementById('learnedWeights') || {}).textContent.replace(/\s+/g, ' ').trim() });
    };
    await one('learner', 'Twelve weeks of mornings and lifts that follow sleep, six days with a worse second session, and a lift this morning. Reached: learned weights and calibration, a drain factor other than 1, scored sessions', async () => {
      await seedLearner(5);
      await logStrength(0, 'full_body', [strengthEx('Back Squat', 'quads_knees', 4, 5, 108), strengthEx('Bench Press', 'chest', 4, 6, 82)], 'today');
    });
    await one('too few sessions', 'Eight weeks of mornings and six lifts: starting weights, drain factor 1', async () => {
      await seedMornings(56, 3);
      for (const d of [2, 5, 9, 12, 16, 19]) await logStrength(d, 'full_body', [strengthEx('Back Squat', 'quads_knees', 4, 5, 100 + d % 3)]);
    });
    out.learning = { description: 'computeSystemicReadiness(today) and learnWeights(today) with the calibration per10; learnedDrainFactor and computeCharge; sessionPerformance on each day with two sessions; performanceForDates(this week); the last score sample (minus at and load) and the "What the score is made of" text', cases };
  }

  /* =============== TOP UP AND REBALANCE (Build > Program > More) =============== */
  {
    const lib = (name, sets, reps) => {
      const id = Object.keys(EXERCISE_LIBRARY).sort().find(i => EXERCISE_LIBRARY[i].name === name);
      const e = id ? EXERCISE_LIBRARY[id] : {};
      return { exerciseId: id || null, name, area: e.area || null, secondaryArea: e.secondaryArea || null, movement: e.movement || null, sets, reps };
    };
    const block = (tag, focus, exercises) => ({ type: 'strength', details: { workoutTag: tag, plannedFocus: focus, exercises } });
    const fullBody = () => block('full_body', 'strength', [lib('Back Squat', 3, 5), lib('Bench Press', 3, 6)]);
    const week = getWeekDatesForOffset(0), next = getWeekDatesForOffset(1);
    const diffOf = (a, b) => { const o = {}; for (const k of [...new Set([...Object.keys(a), ...Object.keys(b)])].sort()) if (!/^bk:|^firstLightSeen$/.test(k) && JSON.stringify(a[k]) !== JSON.stringify(b[k])) o[k] = b[k] === undefined ? null : b[k]; return o; };
    const cases = [];
    const top = async (name, desc, seed) => {
      /* The experience the last Generate set is module state; a fresh launch has none. */
      await wipe(); CURRENT_ATHLETE_EXPERIENCE = null; await seed();
      const stored = await snapshot();
      const result = await safe(() => topUpSmallMuscleWork());
      cases.push({ name, description: desc, action: 'topup', stored, result, writes: diffOf(stored, await snapshot()) });
    };
    const reb = async (name, desc, seed) => {
      await wipe(); await seed();
      const stored = await snapshot();
      const orig = window.confirmInPlace; window.confirmInPlace = async () => true;
      let toast = null; const origToast = window.showToast; window.showToast = (m) => { toast = m; };
      document.getElementById('rebalanceWeekBtn').click();
      await new Promise(r => setTimeout(r, 1500));
      window.confirmInPlace = orig; window.showToast = origToast;
      cases.push({ name, description: desc, action: 'rebalance', stored, toast, writes: diffOf(stored, await snapshot()) });
    };
    await top('strength, no arm work', 'Mon/Wed/Fri at 60 minutes, strength goal; this week and next planned as squat, bench and row. Reached: biceps and triceps added where they fit, nothing before today', async () => {
      await setup({}); await goals([{ type: 'strength', detail: 'Stronger' }]);
      /* Each day a different length, so which day has the most time to spare never ties (the app
         breaks a tie by the order its storage lists keys in, which is not the same everywhere). */
      for (const [d, n] of [[week[0], 3], [week[2], 3], [week[4], 2], [next[0], 4], [next[2], 2], [next[4], 3]])
        await put(`weekplan:${d}:am`, block('full_body', 'strength', [lib('Back Squat', 3, 5), lib('Bench Press', n, 6)]));
    });
    await top('priority muscles, 45 minutes', 'Four 45-minute days, upper and lower, hypertrophy goal, priorities glutes, calves and side delts. Reached: the priority floor replaces the arm floor; a day with no room is skipped', async () => {
      await setup({ availableDays: ['Mon', 'Tue', 'Thu', 'Sat'], sessionLength: '45' }); await goals([{ type: 'hypertrophy', detail: 'Bigger' }]);
      await put('settings:priorityMuscles', ['glutes', 'calves', 'side_delts']);
      const upper = () => block('upper', 'hypertrophy', [lib('Bench Press', 3, 8), lib('Barbell Row', 3, 8)]);
      const lower = () => block('lower', 'hypertrophy', [lib('Back Squat', 3, 8), lib('Romanian Deadlift', 3, 10)]);
      const fullLower = () => block('lower', 'hypertrophy', [lib('Back Squat', 4, 8), lib('Romanian Deadlift', 3, 10), lib('Walking Lunge', 3, 12), lib('Leg Curl', 3, 12)]);
      const upper2 = () => block('upper', 'hypertrophy', [lib('Bench Press', 4, 8), lib('Barbell Row', 3, 8)]);
      for (const [d, b] of [[week[3], upper()], [week[5], fullLower()], [next[0], upper()], [next[1], lower()], [next[3], upper2()], [next[5], fullLower()]]) await put(`weekplan:${d}:am`, b);
    });
    await top('deload, today logged', 'A deload week with today already lifted. Reached: deload sets, today skipped', async () => {
      await setup({}); await goals([{ type: 'strength', detail: 'Stronger' }]);
      await put(`weekmeta:${week[0]}`, { deload: true });
      for (const d of [week[2], week[4]]) await put(`weekplan:${d}:am`, fullBody());
      await logStrength(0, 'full_body', [strengthEx('Back Squat', 'quads_knees', 4, 5, 100)], 'today');
    });
    await top('nothing short', 'A week that already has its arm work. Reached: nothing added', async () => {
      await setup({}); await goals([{ type: 'strength', detail: 'Stronger' }]);
      const b = () => block('full_body', 'strength', [lib('Back Squat', 4, 5), lib('Bicep Curl', 3, 10), lib('Tricep Pushdown', 3, 12)]);
      for (const d of [week[2], week[4]]) await put(`weekplan:${d}:am`, b());
    });
    await reb('crowded', 'Wed to Sun available, one a day; three sessions on Wednesday and Thursday. Reached: spread to Wednesday, Friday and Sunday', async () => {
      await setup({ availableDays: ['Wed', 'Thu', 'Fri', 'Sat', 'Sun'] });
      await put(`weekplan:${week[2]}:am`, fullBody()); await put(`weekplan:${week[2]}:pm`, { type: 'run', details: { runType: 'easy', distanceKm: 5 } });
      await put(`weekplan:${week[3]}:am`, { type: 'mobility', details: { stretches: [] } });
    });
    await reb('two a day', 'Two a day allowed, Thu and Sat available, three sessions. Reached: morning and evening seats', async () => {
      await setup({ availableDays: ['Thu', 'Sat'], multiSessionOk: true });
      for (const d of [week[2], week[3], week[4]]) await put(`weekplan:${d}:am`, fullBody());
    });
    await reb('no room', 'Only Thursday available and two sessions: not enough open days', async () => {
      await setup({ availableDays: ['Thu'] });
      for (const d of [week[2], week[4]]) await put(`weekplan:${d}:am`, fullBody());
    });
    out.topup = { description: 'Top up (topUpSmallMuscleWork) and Rebalance week (its button, confirmed), on hand-made weeks: what each returns or says and every key it changed', cases };
  }

  /* =============== TWO SESSIONS ON ONE DAY =============== */
  /* The made-up sample (spec/backup-sample.json, handed in by spec-dump as window.__specSample)
     with an upper-body lift added in today's evening slot. Each case lists the records it changed
     on top of the sample, then asks the app which session each way in finds (findLoggedSession,
     todaysBlockAnySlot, freeSlotOn, the floating button and the strip), or opens a session in the
     log sheet and presses Save, and records every key that changed. */
  if (window.__specSample) {
    const cases = [];
    const sample = JSON.parse(window.__specSample);
    const T = todayStr;
    const raw = async () => { const r = await window.storage.list(''); const o = {}; for (const k of (r && r.keys) || []) o[k] = (await window.storage.get(k)).value; return o; };
    const diffRaw = (a, b) => { const o = {}; for (const k of [...new Set([...Object.keys(a), ...Object.keys(b)])].sort()) if (!/^bk:|^df_sess0$|^firstLightSeen$|^scoreLog:|^celebrate-state:/.test(k) && a[k] !== b[k]) o[k] = b[k] === undefined ? null : b[k]; return o; };
    const lift = (name, sets, lo, hi) => { const g = guessTags(name) || {}; return { name, area: g.primary || '', secondaryArea: g.secondary || '', movement: g.movement || '', exerciseId: g.exerciseId || null, sets, repLow: lo, repHigh: hi }; };
    const upper = { type: 'strength', details: { workoutTag: 'upper', plannedFocus: 'strength', exercises: [lift('Bench Press', 3, 5, 8), lift('Pull-up', 3, 6, 10)] } };
    const run = { type: 'run', details: { runType: 'easy', distanceKm: 5, notes: '' } };
    const done = (slot, ts, tag, extra = {}) => ({ date: T, ...(slot ? { slot } : {}), type: 'strength', timestamp: ts, workoutTag: tag, notes: '',
      exercises: [{ name: 'Bench Press', sets: 3, reps: 6, weight: 70, area: 'chest', volume: 1260 }], totalVolume: 1260, ...extra });
    const base = { [`weekplan:${T}:pm`]: upper, [`logging:${T}`]: null, [`logdraft:${T}:am`]: null };
    const seed = async (changes) => {
      await wipe();
      for (const k of Object.keys(sample)) await window.storage.set(k, storageValueFor(sample[k]));
      for (const [k, v] of Object.entries(changes)) { if (v === null) await window.storage.delete(k); else await put(k, v); }
      try { invalidateTrainingSessions(); } catch (e) {}
      todaySessionType = 'strength';
      /* This morning's score and Charge, as a launch on these records works them out: Charge moves
         a lift's weight from history (chargeAdjustFor reads lastSrResult). */
      try { const sr = await computeSystemicReadiness(T); if (sr && sr.available) sr.charge = await computeCharge(sr); lastSrResult = sr; } catch (e) { lastSrResult = null; }
    };
    const ways = async () => {
      const f = async (slot, type) => { const x = await findLoggedSession(T, slot, type); return x ? x.key : null; };
      let fab = null, strip = null;
      try { await refreshHeaderLogBtn(); const b = document.getElementById('logFab'); fab = b ? { word: (b.querySelector('.fab-word') || {}).textContent || '', armed: b.classList.contains('hold-armed') } : null; } catch (e) { fab = { threw: String(e) }; }
      try { await refreshLogStripWord(); strip = (document.getElementById('logStripWord') || {}).textContent || null; } catch (e) { strip = { threw: String(e) }; }
      const any = await todaysBlockAnySlot(), typed = await getTodaysBlockAndSlotForType('strength');
      return { find: { am: await f('am', 'strength'), pm: await f('pm', 'strength'), any: await f(null, 'strength') },
               anySlot: any ? any.slot : null, typeSlot: typed ? typed.slot : null, freeSlot: await freeSlotOn(T), fab, strip };
    };
    /* Opens (date, slot) in the log sheet as its block stands, waits for the rows, presses Save. */
    const saveSlot = async (date, slot) => {
      const before = await raw();
      const block = await blockOn(date, slot);
      await openBlockEditor(date, slot, block);
      for (let i = 0; i < 40; i++) { if (document.querySelector('#weekExerciseRows .edit-row .week-ex-name') || document.getElementById('weekRunDistance')) break; await new Promise(r => setTimeout(r, 50)); }
      document.getElementById('logWeekSessionBtn').click();
      await new Promise(r => setTimeout(r, 1500));
      try { closeBlockEditor(); } catch (e) {}
      return { date, slot, writes: diffRaw(before, await raw()) };
    };
    const add = async (name, desc, changes, act) => {
      await seed(changes);
      cases.push({ name, description: desc, changes, ...(await act()) });
    };
    await add('both planned', 'A lift in each slot, nothing saved or started', base, async () => ({ ways: await ways() }));
    await add('morning saved', 'The morning lift saved with its slot, the evening one planned', { ...base, [`training:${T}:1781600000000`]: done('am', 1781600000000, 'full_body') }, async () => ({ ways: await ways() }));
    await add('evening saved', 'Only the evening lift saved', { ...base, [`training:${T}:1781600000000`]: done('pm', 1781600000000, 'upper') }, async () => ({ ways: await ways() }));
    await add('slotless, morning lift', 'A session saved before sessions carried a slot, with a lift in the morning: it is the morning\u2019s', { ...base, [`training:${T}:1781600000000`]: done(null, 1781600000000, 'full_body') }, async () => ({ ways: await ways() }));
    await add('slotless, morning run', 'The same record with a run in the morning and the lift in the evening: it is the evening\u2019s', { ...base, [`weekplan:${T}:am`]: run, [`training:${T}:1781600000000`]: done(null, 1781600000000, 'upper') }, async () => ({ ways: await ways() }));
    await add('save evening', 'The evening lift opened in the log sheet and saved as it stands', base, async () => ({ saves: [await saveSlot(T, 'pm')] }));
    await add('save evening again', 'The evening lift already saved; opened and saved again, it corrects that record', { ...base, [`training:${T}:1781600000000`]: done('pm', 1781600000000, 'upper') }, async () => ({ saves: [await saveSlot(T, 'pm')] }));
    await add('save morning after evening', 'The evening lift already saved; the morning one opened and saved as it stands', { ...base, [`training:${T}:1781600000000`]: done('pm', 1781600000000, 'upper') }, async () => ({ saves: [await saveSlot(T, 'am')] }));
    await add('save evening, morning run', 'A run in the morning and the lift in the evening: the lift saved, the day\u2019s mirror follows it', { ...base, [`weekplan:${T}:am`]: run }, async () => ({ saves: [await saveSlot(T, 'pm')] }));
    await add('hold to log', 'Both planned, nothing saved or started: Hold logs today\u2019s lift as planned', base, async () => {
      const before = await raw();
      await logTodayAsPlanned();
      await new Promise(r => setTimeout(r, 600));
      try { closeBlockEditor(); } catch (e) {}
      return { writes: diffRaw(before, await raw()) };
    });
    const skip = async (type) => {
      todaySessionType = type;
      const before = await raw();
      document.getElementById('skipTodayWorkoutBtn').click();
      await new Promise(r => setTimeout(r, 600));
      return { writes: diffRaw(before, await raw()) };
    };
    await add('skip today', 'Both planned, the card on lifting: Skip today clears the first lift', base, async () => skip('strength'));
    await add('skip today, run picked', 'A lift in the morning and a run in the evening, the card on running: Skip today clears the run', { ...base, [`weekplan:${T}:pm`]: run }, async () => skip('run'));
    await add('day options', 'Today with both slots taken, and Friday with a morning session: the day\u2019s menu, then Add a second session on Friday and Lifted', base, async () => {
      const menu = async (d) => { await openDayActions(d); await new Promise(r => setTimeout(r, 200));
        const acts = [...document.querySelectorAll('#dayActBody [data-act]')].map(b => ({ act: b.dataset.act, slot: b.dataset.slot || null, label: b.textContent.trim() }));
        const now = [...document.querySelectorAll('#dayActBody .day-act-now > div')].map(x => x.textContent.trim());
        return { date: d, now, acts }; };
      const today = await menu(T);
      const fri = shiftDateStr(T, 2);
      const friday = await menu(fri);
      const before = await raw();
      const addBtn = document.querySelector('#dayActBody [data-act="add"]');
      if (addBtn) addBtn.click();
      await new Promise(r => setTimeout(r, 600));
      const pick = document.querySelector('#blockEditPanel [data-pick-type="strength"]');
      if (pick) pick.click();
      await new Promise(r => setTimeout(r, 900));
      const opened = { date: blockEditDate, slot: blockEditSlot };
      try { closeBlockEditor(); } catch (e) {}
      try { dayActionSheet && dayActionSheet.close(); } catch (e) {}
      return { menus: [today, friday], added: { opened, writes: diffRaw(before, await raw()) } };
    });
    out.slots = { description: 'Two sessions on one day: which session each way in finds, and what Save writes, on the made-up sample with a lift added in today\u2019s evening slot', cases };
  }

  await wipe();
  return out;
})()
