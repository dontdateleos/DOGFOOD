/* SPEC BACKUP — a made-up export file, for the Swift data layer (native/Engine, StoreCore and
   Store). Evaluated inside the running app by tools/spec-dump.mjs on a page whose clock is frozen
   at SPEC_TODAY in Brisbane time, so every date and timestamp is the same on every run.

   It wipes storage, writes a made-up history that touches every key family in
   docs/swift/STORAGE.md (data kinds, settings, caches, flags, device UI prefs, sync and backup
   keys, a snapshot, legacy keys, bare-string values), runs the plan generator so the weekplan
   blocks are the app's own, and then presses the app's own Export button and returns what it put
   in the box: the exact text a phone's export file holds.

   Nothing here is anyone's real data. The login key (sync:cloud:session) is never written.
   The helpers are the same as the first lines of tools/spec-cases.js. Plain script, no imports. */
(async () => {
  /* ---------- helpers (as in spec-cases.js) ---------- */
  const wipe = async () => {
    const res = await window.storage.list('');
    for (const k of (res && res.keys) || []) await window.storage.delete(k);
    try { invalidateTrainingSessions(); } catch (e) {}
    try { invalidateSignalWindows(); } catch (e) {}
    try { _formLevelCache.clear(); _tissueMemo.clear(); } catch (e) {}
    try { _weekPerfCache = null; _drainCache = null; } catch (e) {}
  };
  const put = (k, v) => window.storage.set(k, typeof v === 'string' ? v : JSON.stringify(v));
  const putIfAbsent = async (k, v) => { if (localStorage.getItem(k) === null) await put(k, v); };
  const ago = n => shiftDateStr(todayStr, -n);
  const ahead = n => shiftDateStr(todayStr, n);
  const rng = seed => () => { seed |= 0; seed = seed + 0x6D2B79F5 | 0; let t = Math.imul(seed ^ seed >>> 15, 1 | seed);
    t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; };
  const r1 = (x, d = 1) => Math.round(x * 10 ** d) / 10 ** d;
  const NOW = Date.now();
  const strengthEx = (name, area, sets, reps, weight, extra = {}) =>
    ({ name, area, sets, reps, weight, repsPerSet: Array(sets).fill(reps), volume: sets * reps * weight, ...extra });
  const logStrength = (daysAgo, tag, exercises, id = 's') => put(`training:${ago(daysAgo)}:${id}${daysAgo}`, {
    date: ago(daysAgo), type: 'strength', timestamp: NOW - daysAgo * 864e5, workoutTag: tag,
    exercises, totalVolume: exercises.reduce((a, e) => a + e.volume, 0) });
  const logRun = (daysAgo, runType, km, min) => put(`training:${ago(daysAgo)}:r${daysAgo}`, {
    date: ago(daysAgo), type: 'run', timestamp: NOW - daysAgo * 864e5, runType, distanceKm: km, durationMin: min });

  await wipe();
  const monday = getWeekDatesForOffset(0)[0];
  const lastMonday = shiftDateStr(monday, -7);

  /* ---------- settings the person chooses (2a) ---------- */
  await put('settings:trainingSetup', { availableDays: ['Mon', 'Wed', 'Fri', 'Sat'], sessionLength: '60', multiSessionOk: false,
    bodyweightAll: false, bodyweightMobility: false, useSupersets: false, useDropSets: false, finishers: true, runnerLift: true,
    growth: false, mobilitySlot: 'pm' });
  await put('settings:goalProfile', 'balanced');                 // bare string
  await put('settings:strengthStandardSex', 'female');           // bare string
  await put('settings:birthYear', '1990');                       // bare string that JSON.parse reads as a number
  await put('settings:runStartingPoint', { longestKm: 8, perWeek: 2, date: ago(160) });
  await put('settings:sports', { tennis: { on: true, season: 'off', gameDays: ['Sat'], days: [] } });
  await put('settings:blockTypeOverride', { type: 'hypertrophy', block: 4 });
  await put('settings:priorityMuscles', ['side_delts', 'biceps']);
  await put('settings:rotationWeeks', 2);
  await put('settings:pinnedExercises', ['back_squat']);
  await put('settings:weekLoadUnit', { unit: 'sets' });
  await put('settings:kneeToWall', { l: 9, r: 11, date: ago(40) });
  await put('settings:mobilityAssessment', { scores: { ankles: 3, hips: 2, shoulders: 3, hamstrings: 2, spine: 4 }, lastUpdated: ago(40), scaleVersion: 2 });
  await put('settings:fuelTarget', { protein: 140, adj: -150 });
  await put('settings:fuelFavs', [{ n: 'Oats', cal: 420, p: 18, c: 60, f: 9 }, { n: 'Chicken & rice', cal: 610, p: 45, c: 70, f: 12 }]);
  await put('settings:bodyGoal', { dir: 'maintain', d: ago(150) });
  await put('settings:bedtimeReminder', { on: true, at: NOW - 30 * 864e5 });
  await put('practice:settings', { squat: { on: true, step: 2, challenge: false, topSince: null }, hang: { on: false, step: 0, challenge: false, topSince: null } });
  await put('settings:units', { w: 'kg', d: 'km' });
  await put('settings:haptics', 'off');
  await put('settings:smartRest', 'off');
  await put('settings:healthWrite', 'off');
  await put('settings:workoutReminders', '1');
  await put('settings:appleHealthSync', 'on');
  await put('settings:nativeHealth', 'on');

  /* ---------- goals, history ---------- */
  await put('goals:' + ago(120), { date: ago(120), list: [{ type: 'running', role: 'main', detail: 'First 10 km', targetExercise: '',
    targetWeight: null, targetDistance: 10, targetTime: 60, targetDate: ago(30), isMaintenance: false }], skillGoals: [] });
  await put('goals:' + ago(60), { date: ago(60), list: [
    { type: 'strength', role: 'main', detail: 'Squat 120', targetExercise: 'Back Squat', targetWeight: 120, targetDistance: null, targetTime: null, targetDate: ahead(75), isMaintenance: false, timeline: [], timelineUnit: 'weeks' },
    { type: 'running', role: 'also', detail: 'Keep running', targetExercise: '', targetWeight: null, targetDistance: 10, targetTime: null, targetDate: null, isMaintenance: true, autoBenchmarked: true }],
    skillGoals: [{ category: 'mobility', skill: 'deepsquat', levelIndex: 1, isMaintenance: false },
                 { category: 'exercise', skill: 'pullup', levelIndex: 3, isMaintenance: false, autoGenerated: true, advancedOn: ago(20) }] });
  /* The auto mobility-skill path rewrites the record without its date (STORAGE.md, odd finding 3). */
  await put('goals:' + ago(5), { list: [{ type: 'strength', role: 'main', detail: 'Squat 120', targetExercise: 'Back Squat', targetWeight: 120,
    targetDistance: null, targetTime: null, targetDate: ahead(75), isMaintenance: false }], skillGoals: [{ category: 'mobility', skill: 'deepsquat', levelIndex: 2, isMaintenance: false, autoGenerated: true }] });

  {
    const R = rng(31);
    for (let i = 27; i >= 0; i--) {
      const n = () => R() - 0.5;
      await put(`entry:${ago(i)}`, { date: ago(i), durationHrs: r1(7.4 + n() * 1.2), wakeTimeOura: Math.round(18 + n() * 14),
        hrvOura: Math.round(58 + n() * 10), restingHR: Math.round(52 + n() * 3), respiratoryRate: r1(14.2 + n() * 0.5),
        temperatureDeviation: r1(n() * 0.15, 2), spo2: Math.round(97 + n()) });
    }
  }
  /* One rich morning: every documented field, odd numbers and odd characters. */
  await put(`entry:${ago(1)}`, { date: ago(1), durationHrs: 7.25, sleepEst: 1, wakeClock: '06:40', bedClock: '22:55',
    sleepScoreOura: 82, sleepScoreGarmin: 79, wakeTimeOura: 22, wakeTimeGarmin: 25, awakeMin: 24, hrvGarmin: 61, hrvOura: 57, hrvApple: 48,
    hrvBaseline: 58, restingHR: 54, sleepingHR: 50, hrvStatus: 'balanced', trainingStatus: 'productive', loadRatio: 1.1,
    readinessOura: 80, bodyBattery: 74, alcohol: 1, unwell: 0, tagStress: 1, tagTravel: 1, tagCaffeine: 1, respiratoryRate: 14.1,
    temperatureDeviation: -0.12, wristTempC: 36.21, spo2: 97, hrNadirFrac: 0.35, steps: 8120, activeCalories: 512, mindfulMin: 10,
    sleepSource: 'Apple Watch', appleSleepStages: { deepMin: 62, remMin: 95, coreMin: 248, awakeMin: 24 },
    appleRuns: [{ start: ago(1) + 'T06:05:00.000Z', durationMin: 31.5, distanceKm: 5.02, avgHR: 151, source: 'Apple Watch' }],
    appleWorkouts: [{ type: 'cycling', start: ago(1) + 'T08:00:00.000Z', durationMin: 40, kcal: 310 }],
    appleHealthUnmatched: [{ field: 'odd numbers', value: [0.1, 1e21, 1e-7, -0, 100, 123456789012345680000, 2.5e-8, 0.000001] },
                           { field: 'odd text', value: 'Tab\there, "quotes", back\\slash, a/b, café, 日本, 🏃, bell\u0007, nul\u0000, line\u2028sep, del\u007f' }],
    disagreements: [{ metric: 'sleepScore', ouraValue: 82, garminValue: 79, delta: 3, thresholdUsed: 10 }], algoVersion: 'v3' });

  /* Eight weeks of lifting and running (as seedLifter and seedRunner, shorter). */
  for (let w = 7; w >= 1; w--) {
    const base = w * 7 + 2, k = 7 - w;
    await logStrength(base + 4, 'legs', [strengthEx('Back Squat', 'quads_knees', 4, 5, 90 + 2.5 * k), strengthEx('Romanian Deadlift', 'hamstrings', 3, 8, 70 + 2.5 * Math.floor(k / 2))]);
    await logStrength(base + 2, 'push', [strengthEx('Bench Press', 'chest', 4, 6, 70 + 1.25 * k), strengthEx('Overhead Press', 'front_delts', 3, 8, 40 + 1.25 * Math.floor(k / 2))]);
    await logRun(base + 1, w % 2 ? 'easy' : 'long', r1(6 * Math.pow(1.08, k)), Math.round(6 * Math.pow(1.08, k) * 6.2));
  }
  /* A session saved the way the app saves one: a timestamp id, every field. */
  const ts = NOW - 2 * 864e5;
  await put(`training:${ago(2)}:${ts}`, { date: ago(2), slot: 'am', type: 'strength', timestamp: ts, morningScore: 71, workoutTag: 'lower',
    focus: 'strength', notes: 'Felt good — 5/5 & no pain', durationMin: 52, startedAt: ts - 52 * 6e4, totalVolume: 4200, deload: true,
    exercises: [{ name: 'Back Squat', exerciseId: 'back_squat', sets: 4, reps: 5, repsPerSet: [5, 5, 5, 5], weight: 105, weightPerSet: null,
      area: 'quads_knees', secondaryArea: 'hips', movement: 'squat', volume: 2100, primaryVolume: 1470, secondaryVolume: 630,
      effort: { level: 'hard', label: 'Hard', dropPct: 0, sets: 4, assumesConstantLoad: true, rir: 1, source: 'typed' }, toFailure: false,
      wasReintroSet: false, setTypes: 'nnnf', repsPrefilled: true, weightTyped: true },
      { name: 'Farmer Carry', exerciseId: 'farmer_carry', sets: 3, reps: 1, repsPerSet: [1, 1, 1], weight: 32, weightPerSet: [32, 32, 30],
        area: 'grip', secondaryArea: 'core', movement: 'carry', volume: 2100, primaryVolume: 1470, secondaryVolume: 630, effort: null,
        toFailure: false, wasReintroSet: false, result: 40, resultUnit: 'm' }] });
  await put(`training:${ago(3)}:${ts - 864e5}`, { date: ago(3), slot: 'pm', type: 'run', timestamp: ts - 864e5, runType: 'interval',
    distanceKm: 7.2, durationMin: 41, pace: '5:42/km', avgHR: 158, walkRun: true, plan: '6 x 400 m', planReps: { n: 6, onSec: 90, offSec: 90 },
    healthStart: ago(3) + 'T07:10:00.000Z', healthSource: 'Apple Watch', source: 'Apple Health', notes: '' });
  await put(`training:${ago(4)}:m1`, { date: ago(4), slot: 'pm', type: 'mobility', timestamp: NOW - 4 * 864e5, totalHoldSeconds: 270,
    stretches: [{ name: 'Couch Stretch', sets: 2, holdSeconds: 45, area: 'hips', isReadinessTest: false, perSide: true },
                { name: 'Deep Squat Hold', sets: 1, holdSeconds: 90, area: 'hips', skill: 'deepsquat', levelIndex: 2, isReadinessTest: true, reps: 1, perSide: false, passed: true }] });

  await put(`bodymetrics:${ago(90)}`, { date: ago(90), height: 168, weight: 66.4, bodyFat: 24.5 });
  await put(`bodymetrics:${ago(30)}`, { date: ago(30), weight: 65.9, source: 'manual' });
  await put(`bodymetrics:${ago(3)}`, { date: ago(3), weight: 65.55, bodyFat: 23.8, source: 'Apple Health' });
  await put('injury:' + (NOW - 40 * 864e5), { id: String(NOW - 40 * 864e5), part: 'left knee', type: 'tendinopathy', date: ago(40), initialSeverity: 4,
    onsetSeverity: 5, prevSeverity: 3, movement: 'squat', irritability: 'moderate', halfLife: 45, notes: '', resolved: false, decayFrom: ago(20),
    confirmedOn: ago(30), checkins: [{ d: ago(30), v: 4 }, { d: ago(10), v: 2 }], redFlags: [] });
  await put('injury:' + (NOW - 200 * 864e5), { id: String(NOW - 200 * 864e5), part: 'right shoulder', type: 'sprain_strain', date: ago(200), initialSeverity: 6,
    movement: 'push', irritability: 'high', halfLife: 30, notes: 'Old one', resolved: true, resolvedOn: ago(150) });
  await put(`fuel:${ago(1)}`, { meals: [{ n: 'Oats', cal: 420, p: 18, c: 60, f: 9, t: NOW - 864e5 - 4e7 }, { n: 'Chicken & rice', cal: 610, p: 45, c: 70, f: 12, t: NOW - 864e5 }], water: 1500,
    health: { cal: 1890, p: 112, c: 210, f: 60, waterMl: 1750, at: NOW - 864e5 + 3e7 } });
  await put(`fuel:${todayStr}`, { meals: [{ n: 'Toast', cal: 250, t: NOW - 3e6 }], water: 250 });
  await put(`mind:${ago(1)}`, { sessions: [{ min: 10, at: NOW - 864e5, src: 'timer' }, { min: 5, at: NOW - 8e7, src: 'manual' }] });
  await put(`practice:${ago(1)}`, { squat: 180, hang: 60 });
  await put(`practice:${todayStr}`, { squat: 90, squatHalf: true });
  await put(`condresult:${ago(6)}:cindy`, { date: ago(6), key: 'cindy', kind: 'amrap', bm: true, score: '14 rounds', rpe: 8, at: NOW - 6 * 864e5 });
  await put(`rec:${ago(2)}:${NOW - 2 * 864e5}`, { date: ago(2), type: 'mobility', title: 'Loosen your hips before squats', meta: { mobilityArea: 'hips' }, decision: 'accepted', timestamp: NOW - 2 * 864e5 });
  await put(`rec:${ago(9)}:${NOW - 9 * 864e5}`, { date: ago(9), type: 'deload', title: 'Take an easier week', meta: {}, decision: 'dismissed', timestamp: NOW - 9 * 864e5 });
  await put(`autoAdjust:${todayStr}`, { date: todayStr, applied: { readiness: { at: NOW - 6e5, changes: [{ k: 'field', key: `weekplan:${todayStr}:am`, path: 'details.exercises.0.sets', from: 4, absent: false, to: 3 }],
    notice: 'One set fewer on squats today', line: 'Readiness low', on: todayStr } }, undone: {} });
  await put(`autoAdjust:deload:${lastMonday}`, { date: lastMonday, applied: {}, undone: { deload: { at: NOW - 5 * 864e5, changes: [], notice: 'Deload undone', line: '', on: ago(5) } } });
  await put(`todayAdjustment:${todayStr}`, { date: todayStr, lever: 'reps', delta: -1 });
  await put(`exFlags:${todayStr}`, { back_squat: 'keep', 'Farmer Carry': 'swap' });
  await put(`mobilityPin:${todayStr}`, { date: todayStr, areas: ['hips'] });
  await put(`dayoff:${ago(8)}`, { date: ago(8), at: NOW - 8 * 864e5 });
  await put(`prepDone:${ago(2)}:warmup`, { done: true, at: NOW - 2 * 864e5 });
  await put(`prepDone:${ago(2)}:cooldown`, { done: true, at: NOW - 2 * 864e5 + 36e5 });
  await put(`warmupLog:${ago(2)}`, { date: ago(2), areas: ['hips', 'ankles'], secondsByArea: { hips: 0, ankles: 0 } });
  await put(`postMobilityLog:${ago(2)}`, { date: ago(2), areas: ['hips'], secondsByArea: { hips: 120 } });
  await put(`stretchLedger:${ago(2)}`, { date: ago(2), secondsByArea: { hips: 120, hamstrings: 60 } });
  await put(`mobilityAssessHist:${ago(40)}`, { scores: { ankles: 3, hips: 2, shoulders: 3, hamstrings: 2, spine: 4 }, date: ago(40), scaleVersion: 2 });
  await put(`ktwHist:${ago(40)}`, { l: 9, r: 11, date: ago(40) });
  await put('nextkg:back squat', { kg: 107.5, date: ago(2) });
  await put('nextkg:bench press', { kg: 78.75, date: ago(4) });
  await put(`chargeWoke:${todayStr}`, { v: 68 });
  await put(`morningAsked:${todayStr}`, { at: NOW - 36e5 });
  await put(`logdraft:${todayStr}:am`, { rows: [{ name: 'Back Squat', sets: '4', reps: '5', weight: '107.5', fail: '', rir: '2' }], runMin: '' });
  await put(`logging:${todayStr}`, { at: NOW - 18e5 });

  /* ---------- the app's own plan: blocks, week flags, ledger, block config ---------- */
  await put('goals:' + todayStr, { date: todayStr, list: [{ type: 'strength', role: 'main', detail: 'Squat 120', targetExercise: 'Back Squat', targetWeight: 120 },
    { type: 'running', role: 'also', detail: 'Keep running' }], skillGoals: [{ category: 'mobility', skill: 'deepsquat', levelIndex: 2, isMaintenance: false }] });
  try { await generateMultiWeekProgram(2, 'auto', { includeStrength: true, includeMobility: true, includeRunning: true }); } catch (e) {}
  await putIfAbsent(`weekmeta:${lastMonday}`, { deload: true, manual: true, validatorNotes: [{ kind: 'spacing', date: lastMonday, text: 'Two hard days in a row' }] });
  await putIfAbsent('emphasis:history', { blockIndex: 1, areas: ['hips', 'ankles'], goalType: 'strength', lastSeen: { hips: 1, ankles: 1, spine: 0 } });

  /* ---------- learned and bookkeeping settings (2b) ---------- */
  await putIfAbsent('settings:blockConfig', { length: 6, anchor: shiftDateStr(monday, -28), blockIndex: 1, auto: true, lengths: [6], early: {} });
  await put('settings:runProgressionStart', { date: ago(160), startLevel: 2 });
  await put('settings:returnReason', { since: ago(12), reason: 'none', date: ago(12) });
  await put('settings:localDeloads', { 'Bench Press': { start: lastMonday } });
  await put('settings:earlyDeloads', { [shiftDateStr(monday, -28)]: { week: 4, was: 6, on: lastMonday, manual: true } });
  await put('settings:weightPhase', { decided: { 3: { due: ago(30), known: true, why: 'steady' }, 4: { due: ahead(12), known: false } } });
  await put('settings:benchmarkPlanned', { date: ahead(3), key: 'cindy' });
  await put('settings:exerciseSwaps', { 'barbell row': { from: 'Barbell Row', to: 'Seated Cable Row', count: 2, at: NOW - 20 * 864e5 } });
  await put('settings:swapsShown', { 'Barbell Row→Seated Cable Row': 1 });
  await put('settings:hrvSource', { source: 'hrvOura', since: ago(28) });
  await put('settings:sleepNeed', { h: 7.75, at: NOW - 864e5 });
  await put('settings:bodyGoalCheck', { d: ago(7), delta: -100 });
  await put('settings:updateValidator', { etag: '"made-up-etag"', lastModified: 'Wed, 10 Jun 2026 00:00:00 GMT', version: '2026.11.30.341' });
  await put('settings:disclaimer', '1');
  await put('settings:tzByDate', { [ago(1)]: 600, [todayStr]: 600 });
  await put('settings:nativeHealthLastSync', new Date(NOW - 6e5).toISOString());   // bare ISO string
  await put('settings:nativeHealthAuth', 'v4');
  await put('settings:healthWriteDenied', '1');
  await put('settings:healthWeightSeen', { checked: todayStr, days: 30, latest: { date: ago(3), kg: 65.55 } });
  await put('settings:weekRecap', 'off');
  await put('settings:textSize', '1');     // named only in the sync code's device list: stands for any other settings: key

  /* ---------- caches ---------- */
  await putIfAbsent(`planned_session:${todayStr}`, { date: todayStr, exercises: [{ name: 'Back Squat', sets: 4, repLow: 4, repHigh: 6 }], workoutTag: 'lower' });
  await put(`sessionSummary:${ago(2)}`, JSON.parse(localStorage.getItem(`training:${ago(2)}:${ts}`)));
  await putIfAbsent(`planSummary:${monday}`, { html: '<b>New week</b> &mdash; four days, squats first', at: new Date(NOW).toISOString() });
  await put(`scoreLog:${todayStr}`, [{ at: NOW - 6e5, for: todayStr, shown: 71, raw: 0.7134, pct: 71, gate: null, present: 3, complete: true, mature: true, avail: 3, load: 0.42 }]);
  await put('health:vo2', { day: todayStr, samples: [{ date: ago(20), value: 44.1, source: 'Apple Watch' }, { date: ago(5), value: 44.6, source: 'Apple Watch' }] });

  /* ---------- one-shot flags ---------- */
  await put(`celebrated:pr:${ago(2)}:back squat`, ago(2));
  await put(`celebrated:week:${lastMonday}`, 1);
  await put('celebrated:streak:7', ago(9));
  await put('celebrate-state:goal:squat 120:120', 'near');      // bare string
  await put(`weekreview:seen:${lastMonday}`, ago(2));
  await put(`plan:${todayStr}`, { date: todayStr, planTypes: [] });

  /* ---------- backup and dev ---------- */
  await put('snapshot:' + (NOW - 10 * 864e5), { at: NOW - 10 * 864e5, reason: 'before import', data: { 'settings:units': { w: 'kg', d: 'km' } } });   // the export leaves it out
  await put('testdata:seeded', ['entry:' + ago(1)]);

  /* ---------- device UI prefs ---------- */
  await put('studio:mode', 'white');
  await put('studio:tabcolour', 'on');
  await put('studio:contours', 'off');
  await put('appearance:textScale', '1.1');
  await put('appearance:highContrast', '0');
  await put('masthead', 'Sam');
  await put('cardStack:open', { date: todayStr });
  await put('collapsed:recovery', '1');
  await put('drills:warmup', { date: todayStr, ids: ['couch'], areas: ['hips'], secs: [45] });
  await put('eyes:anim', { blink: false });
  await put('eyes:calm', '1');
  await put('eyes:lastOpen', todayStr);
  await put('eyes:lastScore', { date: todayStr, score: 71 });
  await put('eyes:paths', { a: 'M0 0' });
  await put('flow:auto', 'on');
  await put('dev', '0');
  await put('df_plates', 'gym');
  await put('df_sess0', String(NOW - 18e5));
  await put('mind:run', { endAt: NOW + 3e5, dur: 600 });
  await put('shell2:off', '1');
  await put('purge:last', { at: NOW - 864e5, removed: 0 });
  await put('firstLightSeen', '1');
  await put('installKey', 'made-up-install-key-0001');

  /* ---------- sync and cloud backup (never the login key) ---------- */
  await put('sync:personal', '1');
  await put('sync:state', { lastExportAt: NOW - 864e5 });
  await put('sync:history', []);
  await put('bk:ts', { [`entry:${ago(1)}`]: [NOW - 864e5, 0] });
  await put('bk:meta', { uid: 'made-up-user', pulledAt: NOW - 864e5, pushedAt: NOW - 864e5, at: NOW - 864e5 });
  await put('bk:offer', NOW - 7 * 864e5);

  /* ---------- legacy keys the app removes on sight ---------- */
  await put('collapsed:warmup', '1');
  await put('entry:', { date: '' });
  /* A stored JSON string (not bare): exports as a plain string, not __raw. */
  await put('settings:units', { w: 'kg', d: 'km' });
  await put('eyes:lastOpen', JSON.stringify(todayStr));

  /* ---------- the app's own export ---------- */
  const btn = document.getElementById('exportAllBtn'), out = document.getElementById('exportOutput'), res = document.getElementById('exportResult');
  out.value = ''; res.textContent = '';
  btn.click();
  for (let i = 0; i < 200 && !/^Exported|^Export failed/.test(res.textContent); i++) await new Promise(r => setTimeout(r, 25));
  if (!/^Exported/.test(res.textContent)) throw new Error('export did not finish: ' + res.textContent);
  return out.value;
})()
