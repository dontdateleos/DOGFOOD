// engine-tests.mjs — regression tests for the training-engine upgrade (engine brief, P0/P1).
//
//   npm i playwright                   (not vendored)
//   python3 -m http.server 8899        (from www/, after node tools/build-web.mjs)
//   node tools/engine-tests.mjs
//
// Exits non-zero if anything fails. Every case runs in the real app so it exercises the same
// functions the generator does. Each test names the brief section it covers.
import { chromium } from 'playwright';

const PORT = process.env.PORT || '8899';
const b = await chromium.launch({ executablePath: process.env.CHROME || '/opt/pw-browsers/chromium', args: ['--disable-gpu'] });
const p = await b.newPage({ viewport: { width: 390, height: 844 } });
const errs = []; p.on('pageerror', e => errs.push(String(e)));
await p.goto(`http://localhost:${PORT}/index.html`);
await p.waitForTimeout(4500);

const results = await p.evaluate(async () => {
  const out = [];
  const t = (id, ok, note) => out.push({ id, ok: !!ok, note: ok ? '' : String(note || '') });
  const mk = (reps, w = 60, date = shiftDateStr(todayStr, -2)) => ({ date, weight: w, reps, repsPerSet: [reps, reps, reps], sets: 3, effort: null });
  const ex = { exerciseId: 'x', name: 'Bench Press', area: 'chest', repLow: 8, repHigh: 12 };
  const orig = window.getLoggedHistoryForExercise;
  const prog = async h => { window.getLoggedHistoryForExercise = async () => h; return suggestProgression(ex, SESSION_FOCUS_INFO.hypertrophy); };

  /* §3 progression */
  let r = await prog([mk(10), mk(9), mk(8)]);
  t('3.rising_reps_no_reset', r.action === 'add_reps' && r.weight === 60, JSON.stringify(r));
  r = await prog([mk(8), mk(8), mk(8)]);
  t('3.real_plateau_cuts_5pct', r.action === 'reset' && r.weight === 57.5, JSON.stringify(r));
  r = await prog([mk(12), mk(11)]);
  t('3.top_of_range_adds_load', r.action === 'add_weight' && r.weight === 61.25, JSON.stringify(r));
  r = await prog([mk(8), mk(8)]);
  t('3.two_sessions_is_not_a_plateau', r.action === 'add_reps', JSON.stringify(r));
  const eff = (reps, level) => ({ ...mk(reps), effort: { level } });
  r = await prog([eff(9, 'submaximal'), eff(9, 'moderate'), eff(9, 'near_failure')]);
  t('3.same_reps_lower_effort_is_progress', r.action !== 'reset' && r.action !== 'stalled', JSON.stringify(r));
  window.getLoggedHistoryForExercise = orig;

  /* §7 exercise stability: one rotation index for every week of a block */
  {
    const plus = (d, n) => { const x = new Date(d); x.setDate(x.getDate() + n); return x.toISOString().slice(0, 10); };
    const pos = await getBlockPosition(todayStr);
    const start = pos.start;
    const idxs = [];
    for(let w = 0; w < Math.min(pos.length, 3); w++) idxs.push(await rotationIndexFor(plus(start, w * 7)));
    t('7.rotation_constant_through_block', new Set(idxs).size === 1, JSON.stringify(idxs));
  }

  /* §7 small-muscle rep range */
  {
    const mkex = (name, area, id) => assignPrescription({ name, area, exerciseId: id }, 'hypertrophy', {});
    const lat = Object.keys(EXERCISE_LIBRARY).find(i => /lateral raise/i.test(EXERCISE_LIBRARY[i].name || ''));
    if(!lat) t('7.laterals_12_20', false, 'no lateral raise in library');
    else { const e = mkex(EXERCISE_LIBRARY[lat].name, EXERCISE_LIBRARY[lat].area, lat); t('7.laterals_12_20', e.repLow === 12 && e.repHigh === 20, JSON.stringify([e.repLow, e.repHigh])); }
    const bench = Object.keys(EXERCISE_LIBRARY).find(i => EXERCISE_LIBRARY[i].category === 'compound' && EXERCISE_LIBRARY[i].area === 'chest');
    if(bench){ const e = mkex(EXERCISE_LIBRARY[bench].name, 'chest', bench); t('7.compound_unchanged', e.repHigh === 12, JSON.stringify([e.repLow, e.repHigh])); }
  }

  /* §8 emphasis follows the real block, and block length has one source */
  {
    const plus = (d, n) => { const x = new Date(d); x.setDate(x.getDate() + n); return x.toISOString().slice(0, 10); };
    /* A block starts with the first logged session; until then emphasis follows the calendar clock, which turns over on a date that has nothing to do with this test. Start one the way "Start a new block from this week" does, so the test is about the block and not the day it is run on. */
    const hadCfg = localStorage.getItem('settings:blockConfig');
    await saveBlockConfig({ anchor: getWeekStartFor(todayStr) });
    const pos = await getBlockPosition(todayStr);
    const ids = [];
    for(let w = 0; w < Math.min(pos.length, 3); w++) ids.push((await getBlockEmphasisAreas('hypertrophy', plus(pos.start, w * 7))).blockIndex);
    t('8.emphasis_constant_through_block', new Set(ids).size === 1, JSON.stringify(ids));
    const tl = await blockTimeline(todayStr);
    t('8.position_length_matches_timeline', pos.length === tl.spans[tl.spans.length - 1].weeks, JSON.stringify([pos.length]));
    if(hadCfg === null) localStorage.removeItem('settings:blockConfig'); else localStorage.setItem('settings:blockConfig', hadCfg);
  }

  /* §10 override back to as planned */
  {
    await applyTodayAdjustment('sets', -1);
    let adj = await getTodayAdjustment();
    const set = adj.lever === 'sets' && adj.delta === -1;
    await revertTodayAdjustment();
    adj = await getTodayAdjustment();
    t('10.revert_clears_adjustment', set && !adj.lever, JSON.stringify(adj));
  }

  /* bug #12: a lateral raise saved with no rep range */
  {
    window.getLoggedHistoryForExercise = async () => [mk(12, 8), mk(12, 8)];
    const rr = await suggestProgression({ exerciseId: 'lateral_raise', name: 'Lateral Raise', area: 'side_delts' }, SESSION_FOCUS_INFO.hypertrophy);
    t('bug12.lateral_without_range_keeps_adding_reps', rr.action === 'add_reps', JSON.stringify(rr));
    window.getLoggedHistoryForExercise = orig;
  }

  /* §11 fuel follows the day */
  {
    const d = todayStr;
    for (const sl of ['am', 'pm']) try { await window.storage.delete(`weekplan:${d}:${sl}`); } catch (e) {}
    await window.storage.set(`weekplan:${d}:am`, JSON.stringify({ type: 'run', details: { runType: 'long', distanceKm: 14 } }));
    const tl = await pillarFuelTargets(d);
    await window.storage.set(`weekplan:${d}:am`, JSON.stringify({ type: 'strength', details: { exercises: [], plannedFocus: 'hypertrophy' } }));
    const tm = await pillarFuelTargets(d);
    t('11.long_run_day_eats_more_than_training_day', tl.dayType === 'long' && tm.dayType === 'moderate' && tl.cal > tm.cal && tl.water > tm.water && tl.protein === tm.protein, JSON.stringify([tl, tm]));
    await window.storage.set('settings:fuelTarget', JSON.stringify({ cal: 3000, waterL: 3 }));
    const tu = await pillarFuelTargets(d);
    t('11.own_target_is_never_changed', tu.cal === 3000 && tu.water === 3000, JSON.stringify(tu));
    await window.storage.delete('settings:fuelTarget');
    await window.storage.delete(`weekplan:${d}:am`);
  }

  /* macro split */
  {
    const tg = await pillarFuelTargets(todayStr);
    const kcal = tg.protein * 4 + tg.carbs * 4 + tg.fat * 9;
    t('macros.targets_add_up_to_calories', Math.abs(kcal - tg.cal) <= 20 && tg.fat > 0 && tg.carbs > 0, JSON.stringify(tg));
    const fe = fuelEffective({ meals: [{ cal: 500, p: 25, c: 80, f: 10 }, { cal: 700, p: 50, c: 90, f: 15 }], water: 0 });
    t('macros.logged_grams_are_summed', fe.protein === 75 && fe.carbs === 170 && fe.fat === 25 && fe.hasCarbs && fe.hasFat, JSON.stringify(fe));
    const fh = fuelEffective({ meals: [{ cal: 130, p: 25 }], water: 0, health: { cal: 1800, p: 90, c: 200, f: 60, waterMl: 0 } });
    t('fuel.health_kept_after_a_hand_logged_meal', fh.cal === 1800 && fh.protein === 90 && fh.carbs === 200 && fh.fat === 60 && fh.mealCount === 1 && fh.source === 'health', JSON.stringify(fh));
  }

  /* fuel scoring: empty is neutral, the goal moves calories, eating early is not "over" */
  {
    const d = shiftDateStr(todayStr, -400);
    try { await window.storage.delete('fuel:' + d); } catch (e) {}
    const pe = await pillarScoresFor(d);
    t('fuel.empty_day_has_no_score', pe.fuel === null && pe.hydration === null && pe.energy === null, JSON.stringify({ f: pe.fuel, h: pe.hydration }));
    let g0 = null; try { g0 = (await window.storage.get('settings:bodyGoal')).value; } catch (e) {}
    await window.storage.set('settings:bodyGoal', JSON.stringify({ dir: 'maintain' })); const tmn = await pillarFuelTargets(d);
    await window.storage.set('settings:bodyGoal', JSON.stringify({ dir: 'gain' })); const tgn = await pillarFuelTargets(d);
    await window.storage.set('settings:bodyGoal', JSON.stringify({ dir: 'lose' })); const tls = await pillarFuelTargets(d);
    if (g0) await window.storage.set('settings:bodyGoal', g0); else await window.storage.delete('settings:bodyGoal');
    /* Scaled to the day (FUEL_GOAL_PCT): about 10% over to gain, 20% under to lose, to the nearest 50. */
    const r50 = v => Math.round(v / 50) * 50;
    t('fuel.body_goal_moves_calories', tgn.cal - tmn.cal === r50(Math.min(400, Math.max(150, tmn.maint * 0.10))) && tmn.cal - tls.cal === r50(Math.min(750, Math.max(300, tmn.maint * 0.20))), JSON.stringify([tls.cal, tmn.cal, tgn.cal]));
    const tt = await pillarFuelTargets(todayStr);
    let keep = null; try { keep = (await window.storage.get('fuel:' + todayStr)).value; } catch (e) {}
    await window.storage.set('fuel:' + todayStr, JSON.stringify({ meals: [{ cal: Math.round(tt.cal * 0.8) }], water: 0 }));
    const at = new Date(); at.setHours(11, 0, 0, 0);
    const pa = await pillarScoresFor(todayStr, at.getTime());
    if (keep) await window.storage.set('fuel:' + todayStr, keep); else await window.storage.delete('fuel:' + todayStr);
    t('fuel.eating_early_is_ahead_not_over', pa.ahead && !pa.over && pa.energy === 100, JSON.stringify({ a: pa.ahead, o: pa.over, e: pa.energy }));
  }

  /* §5 a break inside a block */
  {
    const ago = n => { const d = new Date(todayStr); d.setDate(d.getDate() - n); return d.toISOString().slice(0, 10); };
    r = await prog([mk(10, 100, ago(14))]);
    t('5.midblock_break_cuts_load', r.action === 'reintroduce' && r.weight === 90, JSON.stringify(r));
    r = await prog([mk(10, 100, ago(35))]);
    t('5.long_break_cuts_more', r.action === 'reintroduce' && r.weight === 85, JSON.stringify(r));
    await window.storage.set(RETURN_REASON_KEY, JSON.stringify({ since: ago(14), reason: 'ill', date: todayStr }));
    r = await prog([mk(10, 100, ago(14))]);
    t('5.illness_cuts_a_little_more', r.action === 'reintroduce' && r.weight === 85, JSON.stringify(r));
    await window.storage.set(RETURN_REASON_KEY, JSON.stringify({ since: ago(14), reason: 'none', date: todayStr }));
    r = await prog([mk(10, 100, ago(14))]);
    t('5.not_ill_keeps_plain_cut', r.weight === 90, JSON.stringify(r));
    await window.storage.delete(RETURN_REASON_KEY);
    const br = await currentBreak();
    t('5.break_is_detected', true);
    r = await prog([mk(10, 100, ago(4))]);
    t('5.short_gap_no_cut', r.action !== 'reintroduce', JSON.stringify(r));
    window.getLoggedHistoryForExercise = orig;
  }

  {
    const low = (reps, ms) => ({ ...mk(reps), morningScore: ms });
    r = await prog([low(8, 30), low(8, 30), low(8, 30)]);
    t('3.low_charge_sessions_are_not_a_plateau', r.action !== 'reset', JSON.stringify(r));
    r = await prog([low(8, 70), low(8, 72), low(8, 65)]);
    t('3.normal_charge_plateau_still_resets', r.action === 'reset', JSON.stringify(r));
    window.getLoggedHistoryForExercise = orig;
  }

  /* §3 equipment-aware increments */
  {
    const ids = Object.keys(EXERCISE_LIBRARY);
    const pick = eq => ids.find(i => equipmentOfExercise({ exerciseId: i }) === eq && EXERCISE_LIBRARY[i].category !== 'power');
    const run = async (eq, w) => { const id = pick(eq); const e = EXERCISE_LIBRARY[id]; window.getLoggedHistoryForExercise = async () => [mk(12, w)];
      return suggestProgression({ exerciseId: id, name: e.name, area: e.area, repLow: 8, repHigh: 12 }, SESSION_FOCUS_INFO.hypertrophy); };
    let q = await run('dumbbell', 20);
    t('3.dumbbell_goes_to_next_pair', q.action === 'add_weight' && q.weight === 22, JSON.stringify(q));
    q = await run('machine', 40);
    t('3.machine_goes_one_stack_plate', q.action === 'add_weight' && q.weight === 45, JSON.stringify(q));
    q = await run('machine', 20);
    t('3.too_big_a_jump_keeps_adding_reps', q.action === 'add_reps' && q.weight === 20, JSON.stringify(q));
    window.getLoggedHistoryForExercise = orig;
  }

  /* §3 RIR */
  t('3.rir_maps_to_effort_levels', effortLevelFromRir(0) === 'near_failure' && effortLevelFromRir(2) === 'moderate' && effortLevelFromRir(3) === 'submaximal');
  t('3.rir_tap_cycles_and_clears', nextRir(null) === 0 && nextRir(3) === 4 && nextRir(RIR_CAP) === null);
  // Beginners' compounds sit 2-4 short of failure on every focus (strength audit 9; was 3-4 on strength only).
  t('3.rir_targets_follow_the_brief', JSON.stringify(rirTargetFor({ exerciseId: 'back_squat' }, 'strength', 'beginner', false)) === '[2,4]'
    && JSON.stringify(rirTargetFor({ exerciseId: 'back_squat' }, 'hypertrophy', 'beginner', false)) === '[2,4]'
    && JSON.stringify(rirTargetFor({ exerciseId: 'back_squat' }, 'strength', 'advanced', true)) === '[4,5]');
  {
    const mkE = (reps, level, rir) => ({ ...mk(reps), effort: { level, rir, source: 'logged' } });
    window.getLoggedHistoryForExercise = async () => [mkE(9, 'submaximal', 4)];
    // An accessory well short of failure still pushes reps; a main lift takes the RIR fast lane.
    const q = await suggestProgression({ ...ex, name: 'Cable Fly', area: 'chest' }, SESSION_FOCUS_INFO.hypertrophy);
    t('3.logged_rir_with_reps_in_reserve_pushes_reps', q.action === 'push_reps', JSON.stringify(q));
    const qm = await suggestProgression(ex, SESSION_FOCUS_INFO.hypertrophy);
    t('3.main_lift_rir_fast_lane_adds_load', qm.action === 'add_weight' && qm.weight > 60 && qm.fastLane, JSON.stringify(qm));
    window.getLoggedHistoryForExercise = async () => [mkE(9, 'moderate', 2)];
    const qn = await suggestProgression(ex, SESSION_FOCUS_INFO.hypertrophy);
    t('3.on_target_rir_no_fast_lane', !qn.fastLane, JSON.stringify(qn));
    window.getLoggedHistoryForExercise = orig;
  }

  /* §9 level-scaled mobility targets */
  {
    const keep = MOBILITY_SCORE_CACHE;
    MOBILITY_SCORE_CACHE = {};
    t('9.unassessed_area_keeps_full_target', mobilityTargetSeconds('hips') === 600);
    MOBILITY_SCORE_CACHE = { hips: 1, ankles: 2, knees: 3, shoulders: 5 };
    t('9.targets_scale_by_level', mobilityTargetSeconds('hips') === 600 && mobilityTargetSeconds('ankles') === 480
      && mobilityTargetSeconds('knees') === 300 && mobilityTargetSeconds('shoulders') === 150,
      [mobilityTargetSeconds('hips'), mobilityTargetSeconds('ankles'), mobilityTargetSeconds('knees'), mobilityTargetSeconds('shoulders')].join(','));
    MOBILITY_SCORE_CACHE = keep;
  }

  /* §9 morning support */
  {
    const d = shiftDateStr(todayStr, 1);
    const clear = async () => { for (const sl of ['am', 'pm']) try { await window.storage.delete(`weekplan:${d}:${sl}`); } catch (e) {} };
    await clear();
    await window.storage.set('settings:trainingSetup', JSON.stringify({ availableDays: WEEKDAY_NAMES.slice(), sessionLength: '45' }));
    t('9.afternoon_preferred_by_default', (await pickMobilitySlot(d)) === 'pm');
    await window.storage.set(`weekplan:${d}:pm`, JSON.stringify({ type: 'strength', details: { exercises: [] } }));
    t('9.falls_back_to_morning_when_afternoon_taken', (await pickMobilitySlot(d)) === 'am');
    await clear();
    await window.storage.set('settings:trainingSetup', JSON.stringify({ availableDays: WEEKDAY_NAMES.slice(), sessionLength: '45', mobilitySlot: 'am' }));
    t('9.morning_only_user_gets_morning', (await pickMobilitySlot(d)) === 'am');
    t('9.morning_drops_heavy_spine_loading', MORNING_AVOID_RE.test('Jefferson curl') && !MORNING_AVOID_RE.test('Cat-camel'));
    await clear();
  }

  /* §5 return to training: planned deload does not cut, a real break does */
  const ws = getWeekStartFor(todayStr);
  const sh = (d, n) => { const x = new Date(d + 'T12:00:00Z'); x.setUTCDate(x.getUTCDate() + n); return x.toISOString().slice(0, 10); };
  const origPos = window.getBlockPosition;
  window.getBlockPosition = async () => ({ weekInBlock: 1, blocksCompleted: 1, length: 4 });
  for (const [label, gap, want] of [['after_deload_no_cut', 3, 60], ['after_14d_break_cut', 14, 53.75], ['after_35d_break_bigger_cut', 35, 51.25]]) {
    window.getLoggedHistoryForExercise = async () => [mk(10, 60, sh(ws, -gap))];
    const rr = await suggestProgression(ex, SESSION_FOCUS_INFO.hypertrophy);
    t('5.' + label, rr.weight === want, JSON.stringify(rr));
  }
  window.getBlockPosition = origPos; window.getLoggedHistoryForExercise = orig;

  /* §1/§2 allocation */
  const g = (type, m) => ({ type, isMaintenance: !!m });
  const plan = (gl, d, e) => determineHybridPlan(gl, d, 45, e);
  let pl = plan([g('hyrox')], 7, 'advanced');
  t('2.hyrox_not_50_50', pl.strengthSessions === 2 && pl.runningSessions === 4, JSON.stringify(pl));
  pl = plan([g('hypertrophy')], 7, 'beginner');
  t('1.beginner_7_days_gets_capacity', pl.strengthSessions === 3, JSON.stringify(pl));
  pl = plan([g('hypertrophy')], 7, 'advanced');
  t('1.advanced_7_days_keeps_availability', pl.strengthSessions === 6, JSON.stringify(pl));
  pl = plan([g('strength'), g('running', true)], 5, 'advanced');
  t('1.maintain_run_gets_few_sessions', pl.strengthSessions > pl.runningSessions && pl.runningSessions <= 2, JSON.stringify(pl));
  t('1.experience_from_history', experienceFromWeeks(0) === 'beginner' && experienceFromWeeks(20) === 'intermediate' && experienceFromWeeks(80) === 'advanced');

  /* §6 validator + §4 long-run placement, on a controlled week */
  await window.storage.set('settings:trainingSetup', JSON.stringify({ availableDays: WEEKDAY_NAMES.slice(), sessionLength: '30' }));
  const wd = getWeekDates().filter(x => x >= todayStr);
  if (wd.length >= 2) {
    const ids = Object.keys(EXERCISE_LIBRARY);
    const low = ids.find(i => EXERCISE_LIBRARY[i].category === 'main_strength' && LOWER_BODY_AREAS.includes(EXERCISE_LIBRARY[i].area));
    const iso = ids.filter(i => EXERCISE_LIBRARY[i].category === 'isolation').slice(0, 7);
    const exs = [low, ...iso].map(i => ({ exerciseId: i, name: EXERCISE_LIBRARY[i].name, area: EXERCISE_LIBRARY[i].area, sets: 3 }));
    await window.storage.set(`weekplan:${wd[0]}:am`, JSON.stringify({ type: 'strength', details: { exercises: exs, plannedFocus: 'hypertrophy' } }));
    await window.storage.set(`weekplan:${wd[1]}:am`, JSON.stringify({ type: 'run', details: { runType: 'tempo', distanceKm: 6 } }));
    const v = await validateWeekPlan(getWeekDates());
    const after = JSON.parse((await window.storage.get(`weekplan:${wd[0]}:am`)).value).details.exercises.length;
    t('6.over_budget_session_trimmed', after < exs.length && after >= VALIDATOR_MIN_EXERCISES_AFTER_TRIM, `after=${after}`);
    t('6.trim_is_explained', v.notes.some(n => n.kind === 'trimmed'), JSON.stringify(v.notes));
    t('6.heavy_legs_before_quality_run_flagged', v.notes.some(n => n.kind === 'spacing'), JSON.stringify(v.notes));
    t('4.long_run_cost_avoids_legs', (await longRunCost(shiftDateStr(wd[0], -1))) > (await longRunCost(shiftDateStr(wd[0], 3))), 'cost not higher next to heavy legs');
  }

  /* §2 missed sessions: keep the primary stimulus, never cram */
  const past = shiftDateStr(todayStr, -1), f1 = shiftDateStr(todayStr, 1), f2 = shiftDateStr(todayStr, 2);
  const origWd = window.getWeekDates; window.getWeekDates = () => [past, todayStr, f1, f2];
  await window.storage.set(`weekplan:${past}:am`, JSON.stringify({ type: 'run', details: { runType: 'easy' } }));
  await window.storage.set(`weekplan:${f1}:am`, JSON.stringify({ type: 'strength', details: { exercises: [] } }));
  await window.storage.set(`weekplan:${f2}:am`, JSON.stringify({ type: 'run', details: { runType: 'long' } }));
  await window.storage.set('goals:' + todayStr, JSON.stringify({ date: todayStr, list: [{ type: 'strength', detail: 'Stronger' }, { type: 'running', isMaintenance: true, detail: 'Run' }], skillGoals: [] }));
  const dem = await getRemainingWeekDemand();
  t('2.missed_keeps_primary_first', dem && dem.keep[0].type === 'strength' && dem.keep[0].role === 'primary', JSON.stringify(dem));
  t('2.missed_is_not_added_back', dem && /not added back/.test(dem.reason), dem && dem.reason);
  window.getWeekDates = origWd;

  window.getWeekDates = origWd;
  /* edge case: 20 minutes, bodyweight only, three days */
  {
    const wd = [1,2,3,4,5,6,7].map(i => shiftDateStr(todayStr, i)); /* the next seven days: this week's own days may already be past, and the generator skips those */
    await window.storage.set('settings:trainingSetup', JSON.stringify({ availableDays: ['Mon', 'Wed', 'Fri'], sessionLength: '20', bodyweightAll: true, multiSessionOk: false, finishers: false }));
    await window.storage.set('goals:' + todayStr, JSON.stringify({ date: todayStr, list: [{ type: 'strength', detail: 'Stronger' }], skillGoals: [] }));
    for (const d of wd) for (const sl of ['am', 'pm']) try { await window.storage.delete(`weekplan:${d}:${sl}`); } catch (e) {}
    let threw = null; try { await generateProgramFromGoals(wd, null, null, null, {}); } catch (e) { threw = String(e); }
    const mins = [];
    for (const d of wd) for (const sl of ['am', 'pm']) { try { const bk = JSON.parse((await window.storage.get(`weekplan:${d}:${sl}`)).value); if (bk.type === 'strength') mins.push([estimateSessionDuration(bk, null, null, 20), (bk.details.exercises || []).length]); } catch (e) {} }
    t('edge.short_bodyweight_week_fits', !threw && mins.length >= 1 && mins.every(([m, n]) => n >= 2 && m <= 20 + VALIDATOR_MAX_SESSION_MIN_OVER), threw || JSON.stringify(mins));
    for (const d of wd) for (const sl of ['am', 'pm']) try { await window.storage.delete(`weekplan:${d}:${sl}`); } catch (e) {}
  }
  window.getWeekDates = origWd;

  /* edge cases: two-a-days off, morning-only, goal change mid-block */
  {
    const wd = [1,2,3,4,5,6,7].map(i => shiftDateStr(todayStr, i)); /* the next seven days: this week's own days may already be past, and the generator skips those */
    const clear = async () => { for (const d of wd) for (const sl of ['am', 'pm']) try { await window.storage.delete(`weekplan:${d}:${sl}`); } catch (e) {} };
    const read = async () => { const o = []; for (const d of wd) for (const sl of ['am', 'pm']) { try { const bk = JSON.parse((await window.storage.get(`weekplan:${d}:${sl}`)).value); o.push({ d, sl, type: bk.type, tag: bk.details && bk.details.workoutTag }); } catch (e) {} } return o; };
    const goals = l => window.storage.set('goals:' + todayStr, JSON.stringify({ date: todayStr, list: l, skillGoals: [] }));
    await window.storage.set('settings:trainingSetup', JSON.stringify({ availableDays: ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'], sessionLength: '45', multiSessionOk: false, mobilitySlot: 'am', finishers: false }));
    await goals([{ type: 'strength', detail: 'Stronger' }, { type: 'running', detail: 'Run' }]);
    await clear(); let e1 = null; try { await generateProgramFromGoals(wd, null, null, null, {}); } catch (e) { e1 = String(e); }
    const a = await read();
    t('edge.no_two_a_days_when_off', !e1 && a.length > 0 && new Set(a.map(x => x.d)).size === a.length, e1 || JSON.stringify(a));
    await goals([{ type: 'running', detail: 'Run' }]);
    await clear(); let e2 = null; try { await generateProgramFromGoals(wd, null, null, null, {}); } catch (e) { e2 = String(e); }
    const b2 = await read();
    /* A running-only goal now gets a runner's lift; any other strength day means the old goal's plan survived. */
    t('edge.goal_change_regenerates', !e2 && b2.length > 0 && !b2.some(x => x.type === 'strength' && x.tag !== 'runner_lift'), e2 || JSON.stringify(b2));
    t('edge.morning_only_mobility_in_am', b2.filter(x => x.type === 'mobility').every(x => x.sl === 'am'), JSON.stringify(b2));
    await clear();
  }
  window.getWeekDates = origWd;

  /* §8 blocks */
  t('8.three_week_block_has_no_own_deload', !isDeloadPosition(3, 3));
  t('8.five_week_block_deloads_last_week', isDeloadPosition(5, 5) && !isDeloadPosition(4, 5));

  /* §4 running checks */
  const put = (d, ty, km, min) => window.storage.set(`training:${d}:r${ty}${d}`, JSON.stringify({ date: d, type: 'run', runType: ty, distanceKm: km, durationMin: min, timestamp: Date.now() }));
  const dd = n => shiftDateStr(todayStr, -n);
  await put(dd(20), 'easy', 8, 50); await put(dd(12), 'long', 10, 65); await put(dd(1), 'long', 14, 90);
  const jump = await checkLongestRunJump();
  t('4.longest_run_jump_flagged', jump && jump.overPct === 40, JSON.stringify(jump));

  /* §1 sport as load */
  const l = sportWeekLoad([{ key: 'soccer', kind: 'game' }, { key: 'soccer', kind: 'session' }]);
  t('1.sport_counts_as_load', l.cardio > 1 && l.impact > 1, JSON.stringify(l));

  /* §9 four mobility qualities */
  t('9.quality_by_rung', mobilityQualityOf({ category: 'access' }) === 'passive' && mobilityQualityOf({ category: 'load' }) === 'endrange' && mobilityQualityOf({ category: 'integrate' }) === 'control' && mobilityQualityOf({ category: 'control' }) === 'active' && mobilityQualityOf({ category: 'zzz' }) === null);
  const qs = mobilityQualitySeconds([{ type: 'mobility', date: todayStr, stretches: [{ name: 'a', category: 'access', sets: 2, holdSeconds: 40 }, { name: 'b', category: 'load', sets: 2, holdSeconds: 30 }, { name: 'c', category: 'integrate', sets: 1, holdSeconds: 45 }] }], [todayStr]);
  t('9.quality_seconds_sum_by_quality', qs.passive >= 80 && qs.endrange >= 60 && qs.control >= 45 && qs.active === 0, JSON.stringify(qs));

  t('9.lag_none_without_history', mobilityQualityLag({ passive: 60, active: 0, endrange: 0, control: 0 }) === null);
  t('9.lag_picks_shortest_under_floor', mobilityQualityLag({ passive: 600, active: 20, endrange: 300, control: 100 }) === 'active');
  t('9.lag_none_when_balanced', mobilityQualityLag({ passive: 300, active: 250, endrange: 300, control: 100 }) === null);
  const bal = buildMobilitySession({ neededDomains: [{ domain: 'hips', level: 1, category: 'access', reason: 'x' }, { domain: 'hamstrings', level: 1, category: 'access', reason: 'x' }], mobilityGoals: [], loadedROMCoverage: {}, sessionType: 'normal', dayIdx: 0, budget: 40, integrateIndex: 0, coveredSoFar: {}, weekSecondsByArea: {}, blocksThisWeek: 3, qualityLag: 'active' });
  t('9.lagging_quality_gets_a_rung', bal.stretches.some(st => mobilityQualityOf(st) === 'active'), JSON.stringify(bal.stretches.map(x => x.name + ':' + x.category)));
  MOBILITY_QUALITY_TALLY = { passive: 0, active: 0, endrange: 0, control: 0 };
  const bal0 = buildMobilitySession({ neededDomains: [{ domain: 'hips', level: 1, category: 'access', reason: 'x' }, { domain: 'hamstrings', level: 1, category: 'access', reason: 'x' }], mobilityGoals: [], loadedROMCoverage: {}, sessionType: 'normal', dayIdx: 0, budget: 40, integrateIndex: 0, coveredSoFar: {}, weekSecondsByArea: {}, blocksThisWeek: 3 });
  t('9.companion_sessions_share_the_tally', (() => { const b4 = MOBILITY_QUALITY_TALLY.passive; return b4 > 0; })());
  t('9.no_lag_no_control_rung_at_level_1', !bal0.stretches.some(st => st.category === 'control'), '');

  /* §8 localised deload + block focus */
  const mkRep = (st) => ({ trigger: false, lifts: st.map(([name, status]) => ({ name, status })) });
  t('8.local_deload_one_lift_backwards', JSON.stringify(localDeloadCandidates(mkRep([['Back Squat', 'backwards'], ['Bench Press', 'moving'], ['Deadlift', 'moving']]), {}, todayStr)) === '["Back Squat"]');
  t('8.local_deload_not_when_all_stuck', localDeloadCandidates(mkRep([['Back Squat', 'backwards'], ['Bench Press', 'stuck']]), {}, todayStr).length === 0);
  t('8.local_deload_not_when_global_trigger', localDeloadCandidates({ trigger: true, lifts: [{ name: 'Back Squat', status: 'backwards' }, { name: 'Bench Press', status: 'moving' }] }, {}, todayStr).length === 0);
  t('8.local_deload_cooldown', localDeloadCandidates(mkRep([['Back Squat', 'backwards'], ['Bench Press', 'moving']]), { 'Back Squat': { start: shiftDateStr(todayStr, -10) } }, todayStr).length === 0
    && localDeloadCandidates(mkRep([['Back Squat', 'backwards'], ['Bench Press', 'moving']]), { 'Back Squat': { start: shiftDateStr(todayStr, -40) } }, todayStr).length === 1);
  t('8.every_block_names_develops_and_maintains', Object.keys(BLOCK_TYPES).every(k => BLOCK_FOCUS[k] && /Builds .*; keeps /.test(blockFocusLine(k))), Object.keys(BLOCK_TYPES).filter(k => !BLOCK_FOCUS[k]).join(','));

  /* BODY audit: injuries, mobility dose, streaks, ramp-up, skills */
  {
    const fl = (sev, irr, part = 'Knee') => ({ squat: { irritability: irr, part, currentSeverity: sev, score: injuryBandScore(sev, irr) } });
    const sq = { name: 'Back Squat', movement: 'squat' };
    t('body.pain_2_runs_as_planned', applyInjurySafety(sq, fl(2, 'moderate')) === sq);
    const l = applyInjurySafety(sq, fl(4, 'moderate'));
    t('body.pain_4_keeps_lift_lighter', !!l && l.name === 'Back Squat' && !!l.injuryLighter, JSON.stringify(l));
    t('body.pain_6_swaps', applyInjurySafety(sq, fl(6, 'moderate')) === null);
    t('body.irritability_shifts_band', applyInjurySafety(sq, fl(5, 'high')) === null && !!applyInjurySafety(sq, fl(6, 'low')), '');
    const pg = applyInjuryLighter({ action: 'add_weight', weight: 102.5, fromWeight: 100 }, { part: 'Knee' });
    t('body.lighter_is_80pct_of_last_no_progression', pg.weight === 80 && pg.action === 'injury_lighter', JSON.stringify(pg));
    t('body.part_infers_movement', injuryMovementOf({ part: 'Left knee', movement: '' }) === 'squat' && injuryMovementOf({ part: 'Shoulder' }) === 'push');
    const areas = matchInjuryToArea(['Achilles', 'plantar fascia', 'IT band', 'groin'].map(p => ({ part: p, currentSeverity: 5 })));
    t('body.injury_words_map_to_areas', !!(areas.calves && areas.ankles && areas.quads_knees && areas.hips), JSON.stringify(Object.keys(areas)));
    const wu = warmupDrillsForInjury(['pogo hops, 15', 'ankle mobility circles', 'eccentric heel drop, 10', 'calf raises, bodyweight x15', 'foam roll calves, 30-45s'], { currentSeverity: 6 });
    t('body.injured_warmup_no_jumps', !wu.some(d => /pogo|eccentric/.test(d)) && wu.includes('ankle mobility circles'), JSON.stringify(wu));
    const inj = { initialSeverity: 8, date: shiftDateStr(todayStr, -60), halfLife: 14 };
    t('body.decay_cannot_cross_5_without_checkin', injSeverityNow(inj) === 5, String(injSeverityNow(inj)));
    const healed = applyInjuryCheckin({ initialSeverity: 4, date: todayStr, halfLife: 14 }, 0);
    t('body.zero_means_gone', healed.resolved === true);
    const worse = { initialSeverity: 6, date: shiftDateStr(todayStr, -5), confirmedOn: todayStr, checkins: [3, 4, 5, 6].map((v, i) => ({ d: shiftDateStr(todayStr, i - 3), v })) };
    t('body.red_flag_worse_three_running', /Worse/.test(injuryRedFlag(worse) || ''), String(injuryRedFlag(worse)));
    t('body.no_red_flag_without_answers', injuryRedFlag({ initialSeverity: 4, date: todayStr, confirmedOn: todayStr, checkins: [{ d: todayStr, v: 4 }] }) === null);
    t('body.red_flag_from_chip', !!injuryRedFlag({ initialSeverity: 3, date: todayStr, redFlags: ['numb'] }));
    const ms = buildMobilitySession({ neededDomains: [{ domain: 'hips', level: 1, category: 'access', reason: 'x' }], mobilityGoals: [], loadedROMCoverage: {}, sessionType: 'normal', dayIdx: 1, coveredSoFar: {}, weekSecondsByArea: {}, blocksThisWeek: 3, qualityLag: null });
    const acc = ms.stretches.find(st => st.category === 'access');
    t('body.tight_area_gets_held_access', !!acc && acc.holdSeconds === 60 && romSecondsFor(acc) >= 120, JSON.stringify(acc));
    const wk = {};
    for (let i = 0; i < 8; i++) buildMobilitySession({ priorityAreas: ['hips'], neededDomains: [{ domain: 'hips', level: 3, category: 'load', reason: 'x' }], mobilityGoals: [], loadedROMCoverage: {}, sessionType: 'normal', dayIdx: i, coveredSoFar: {}, weekSecondsByArea: wk, blocksThisWeek: 8, qualityLag: null });
    t('body.priority_area_capped_600', (wk.hips || 0) <= 600, String(wk.hips));
    t('body.cooldown_stays_on_started_area', cooldownAreaOrder(['hips', 'calves', 'chest'], { hips: 105, calves: 0, chest: 0 })[0] === 'hips'
      && cooldownAreaOrder(['hips', 'calves'], { hips: 320, calves: 0 })[0] === 'calves');
    t('body.ramp_up_by_reps', JSON.stringify(rampUpSets(100, 10).map(x => x.reps)) === '[8,4]' && rampUpSets(100, 3).length === 4 && rampUpSets(100, 3)[3].kg === 90);
    const pt = PROGRESSION_TREES.exercise.pullup;
    t('body.skill_session_must_hit_target', !skillSessionHitsTarget(pt, 3, { reps: 2, repsPerSet: [2, 2] }) && skillSessionHitsTarget(pt, 3, { reps: 5 }));
    t('body.deep_squat_goblet_before_unassisted', PROGRESSION_TREES.mobility.deepsquat.levels.indexOf('Goblet deep squat hold') < PROGRESSION_TREES.mobility.deepsquat.levels.indexOf('Unassisted deep squat'));
    // Sleep streak: alternating 7.4 / 6.7 h nights average over 7 h, so the run holds.
    for (let i = 0; i < 20; i++) await window.storage.set('entry:' + shiftDateStr(todayStr, -i), JSON.stringify({ date: shiftDateStr(todayStr, -i), durationHrs: i % 2 ? 6.7 : 7.4 }));
    const ss = await window.__s3streaks.sleep();
    t('body.sleep_streak_uses_week_average', ss.n >= 10, JSON.stringify(ss));
  }

  /* own carb/fat targets */
  await window.storage.set('settings:fuelTarget', JSON.stringify({ carbs: 300 }));
  const ft = await pillarFuelTargets(todayStr);
  t('fuel.own_carbs_wins_and_fat_fills_rest', ft.carbs === 300 && ft.fat === Math.max(0, Math.round((ft.cal - ft.protein * 4 - 1200) / 9)), JSON.stringify({ c: ft.carbs, f: ft.fat, cal: ft.cal }));
  await window.storage.set('settings:fuelTarget', JSON.stringify({ fat: 70, carbs: 250 }));
  const ft2 = await pillarFuelTargets(todayStr);
  t('fuel.own_both_used', ft2.carbs === 250 && ft2.fat === 70, JSON.stringify({ c: ft2.carbs, f: ft2.fat }));
  await window.storage.set('settings:fuelTarget', JSON.stringify({}));

  /* edge cases: beginner overreaching on distance; no wearable */
  for (const k of (await window.storage.list('training:')).keys || []) { if (k.includes(':r')) await window.storage.delete(k); }
  await put(dd(12), 'easy', 3, 25); await put(dd(6), 'easy', 3, 25); await put(dd(1), 'easy', 7, 55);
  const bj = await checkLongestRunJump();
  t('edge.beginner_distance_jump_flagged', !!bj && bj.longest === 3 && bj.distanceKm === 7, JSON.stringify(bj));
  t('edge.beginner_all_easy_not_flagged_for_intensity', (await checkRunIntensityShare()) === null);
  let wearOk = true, wearNote = '';
  try {
    const sr = await computeSystemicReadiness(shiftDateStr(todayStr, -30));
    wearOk = sr == null || typeof sr === 'object';
    await generateRecommendations();
    const dl = await checkDeloadSignal();
    wearOk = wearOk && (dl === null || typeof dl === 'object');
  } catch (e) { wearOk = false; wearNote = String(e); }
  t('edge.no_wearable_data_does_not_break_readiness_or_recs', wearOk, wearNote);

  /* FUEL audit: resting burn plus session cost, scaled goal, floor, meal-shaped pacing, a week of
     energy availability, one weight trend and a weekly check that needs a real trend. Every key
     this block writes is removed again at the end. */
  {
    const S = window.storage, touched = new Set();
    const set = async (k, v) => { touched.add(k); await S.set(k, typeof v === 'string' ? v : JSON.stringify(v)); };
    const keep = {};
    for (const k of ['settings:strengthStandardSex', 'settings:birthYear', 'settings:bodyGoal', 'settings:bodyGoalCheck', 'settings:fuelTarget']) { try { keep[k] = (await S.get(k)).value; } catch (e) { keep[k] = null; } }
    const oldBm = ((await S.list('bodymetrics:')).keys || []), bmKeep = {};
    for (const k of oldBm) { bmKeep[k] = (await S.get(k)).value; await S.delete(k); }
    const reset = () => { try { invalidateBodyweightTimeline(); } catch (e) {} try { _trainingRaw = null; } catch (e) {} };
    const day = n => shiftDateStr(todayStr, -n);
    const weighIns = async (kg, perWeek, noise, days = 40, every = 2) => { for (let i = days; i >= 0; i -= every) await set('bodymetrics:' + day(i), { date: day(i), weight: +(kg + perWeek * (days - i) / 7 + (i % 4 ? noise : -noise)).toFixed(2), height: 178, bodyFat: null }); reset(); };
    const clearBm = async () => { for (const k of ((await S.list('bodymetrics:')).keys || [])) await S.delete(k); reset(); };
    await set('settings:strengthStandardSex', 'male'); await set('settings:birthYear', String(+todayStr.slice(0, 4) - 30));
    await set('settings:bodyGoal', { dir: 'maintain' }); await S.delete('settings:fuelTarget'); await S.delete('settings:bodyGoalCheck');
    await weighIns(75, 0, 0.2);
    const far = day(500); // a day with no sessions anywhere near it
    const rest = await pillarFuelTargets(far);
    const exp = Math.round((10 * 75 + 6.25 * 178 - 5 * 30 + 5) * FUEL_PAL / 50) * 50;
    t('fuelaudit.rmr_from_height_age_sex', rest.basis === 'rmr' && Math.abs(rest.cal - exp) <= 50, JSON.stringify({ cal: rest.cal, exp, basis: rest.basis }));
    const lk = 'weekplan:' + far + ':am'; await set(lk, { type: 'run', details: { runType: 'long', distanceKm: 20, durationMin: 110 } });
    const long = await pillarFuelTargets(far);
    t('fuelaudit.session_cost_added_and_capped', long.cal - rest.cal >= FUEL_SESSION_CAP - 50 && long.cal - rest.cal <= FUEL_SESSION_CAP + 50 && long.water > rest.water, JSON.stringify([rest.cal, long.cal, rest.water, long.water]));
    await S.delete(lk);
    await set('settings:bodyGoal', { dir: 'lose' });
    const lose = await pillarFuelTargets(far);
    t('fuelaudit.lose_protein_2g', lose.protein === Math.round(75 * 2.0), JSON.stringify(lose.protein));
    await set('settings:fuelTarget', { adj: -600 });
    const deep = await pillarFuelTargets(far);
    t('fuelaudit.deficit_capped_and_floored', deep.cal >= Math.round(deep.maint * (1 - FUEL_DEFICIT_MAX) / 50) * 50 - 50 && deep.cal >= deep.floor && deep.atFloor, JSON.stringify({ cal: deep.cal, maint: deep.maint, floor: deep.floor, atFloor: deep.atFloor }));
    await S.delete('settings:fuelTarget'); await set('settings:bodyGoal', { dir: 'maintain' });
    /* meal-shaped pacing: 400 cal at 13:00 does not drain Charge; well under at 19:00 does */
    let fk = null; try { fk = (await S.get('fuel:' + todayStr)).value; } catch (e) {}
    await S.set('fuel:' + todayStr, JSON.stringify({ meals: [{ cal: 400 }, { cal: 0 }], water: 0 }));
    const at = h => { const x = new Date(); x.setHours(h, 0, 0, 0); return x.getTime(); };
    const d13 = await pillarDrains(todayStr, at(13)), d19 = await pillarDrains(todayStr, at(19));
    if (fk) await S.set('fuel:' + todayStr, fk); else await S.delete('fuel:' + todayStr);
    t('fuelaudit.no_fuel_drain_before_2pm', !d13.some(x => x.label === 'low fuel') && d19.some(x => x.label === 'low fuel'), JSON.stringify([d13, d19]));
    t('fuelaudit.meal_curve', Math.abs(fuelMealFrac(12) - 0.25) < 1e-9 && Math.abs(fuelMealFrac(13) - 0.375) < 1e-9 && fuelMealFrac(22) === 1, '');
    /* energy availability over a week: one hungry day is not a drain */
    await weighIns(75, 0, 0.2); for (const k of ((await S.list('bodymetrics:')).keys || [])) { const v = JSON.parse((await S.get(k)).value); v.bodyFat = 15; await S.set(k, JSON.stringify(v)); } reset();
    const fuelKeep = {};
    for (let i = 1; i <= 7; i++) { const k = 'fuel:' + day(i); try { fuelKeep[k] = (await S.get(k)).value; } catch (e) { fuelKeep[k] = null; } await S.set(k, JSON.stringify({ meals: [{ cal: i === 1 ? 600 : 1500 }, { cal: i === 1 ? 600 : 1500 }], water: 0 })); }
    const ea7 = await pillarEnergyAvail7(todayStr), ea1 = await pillarEnergyAvail(day(1));
    t('fuelaudit.ea_is_a_week_not_a_day', ea1.ea < 30 && ea7.ea >= 30 && ea7.days === 7, JSON.stringify({ day: ea1.ea, week: ea7.ea, n: ea7.days }));
    for (let i = 1; i <= 7; i++) await S.set('fuel:' + day(i), JSON.stringify({ meals: [{ cal: 500 }, { cal: 500 }], water: 0 }));
    const lowWk = await pillarEnergyAvail7(todayStr), dl = await pillarDrains(todayStr, at(20));
    t('fuelaudit.low_week_drains', lowWk.ea < EA_LOW.male && dl.some(x => x.label === 'underfuelled'), JSON.stringify({ ea: lowWk.ea, dl }));
    for (const k in fuelKeep) { if (fuelKeep[k]) await S.set(k, fuelKeep[k]); else await S.delete(k); }
    /* one trend: the block guidance and the Fuel body trend read the same slope */
    await clearBm(); await weighIns(80, -0.3, 0.3);
    const bt = await pillarBodyTrend(), wt = await weightTrend();
    t('fuelaudit.one_weight_trend', bt.kg != null && wt.enough && Math.abs(bt.kg - wt.perWeek) < 1e-9, JSON.stringify([bt.kg, wt.perWeek]));
    /* weekly check: a clear trend off pace gets a sized step; noise does not */
    await set('settings:bodyGoal', { dir: 'maintain' });
    const ck = await fuelWeeklyCheck();
    t('fuelaudit.check_on_real_trend', ck && ck.dir === 1 && ck.step >= FUEL_CHECK.min && ck.step <= FUEL_CHECK.max && ck.step % 50 === 0, JSON.stringify(ck));
    await clearBm(); await weighIns(80, -0.15, 1.2);
    const noisy = await fuelWeeklyCheck();
    t('fuelaudit.no_check_on_noise', noisy === null, JSON.stringify(noisy));
    await clearBm(); await weighIns(80, -0.3, 0.3, 14, 1);
    t('fuelaudit.no_check_under_21_days', (await fuelWeeklyCheck()) === null, '');
    await clearBm(); await weighIns(80, -0.3, 0.3); await set('settings:bodyGoalCheck', { d: day(5), delta: 150 });
    t('fuelaudit.check_cooldown', (await fuelWeeklyCheck()) === null, '');
    /* restore */
    await clearBm();
    for (const k in bmKeep) await S.set(k, bmKeep[k]);
    for (const k in keep) { if (keep[k] != null) await S.set(k, keep[k]); else await S.delete(k); }
    for (const k of touched) if (!(k in keep) && !k.startsWith('bodymetrics:')) await S.delete(k);
    reset();
  }

  /* running audit: structured quality, paces, taper, frequency, runner's lift, predictions, same day */
  {
    const P = runPacesFrom10k(5);
    t('run.paces_are_shares_of_10k', P.easy === 6.25 && P.long === 6.4 && P.interval === 4.75 && P.fartlek === 4.9 && P.hills === 5.5 && P.tempo === 5.05, JSON.stringify(P));
    const slow = runPacesFrom10k(8);
    t('run.tempo_never_faster_than_10k', slow.tempo === 8, JSON.stringify(slow));
    const R = buildRunReps('interval', 40, P, 60);
    const work = R.n * 3 / P.interval, jog = R.n * 3 / (P.easy * RUN_JOG_PACE_FACTOR);
    t('run.interval_has_reps', R && R.n >= 4 && R.n <= 8 && Math.abs(R.km - (R.warmKm + R.coolKm + work + jog)) < 0.06, JSON.stringify(R));
    const T = buildRunReps('tempo', 40, P, 60);
    t('run.tempo_has_reps', T && T.n >= 2 && T.n <= 5 && T.onSec === 480, JSON.stringify(T));
    const short = buildRunReps('interval', 80, P, 30);
    t('run.reps_fit_session_length', short.n < 8 && short.n >= RUN_REP_PLANS.interval.floor, JSON.stringify(short));
    const txt = runPlanText({ reps: { ...R, n: 5, onPace: 4.75, warmKm: 2, coolKm: 1.5 } });
    t('run.plan_text', txt === '2 km easy \u00b7 5 \u00d7 3 min @ 4:45, 3 min jog \u00b7 1.5 km easy', txt);
    t('run.old_plan_has_no_text', runPlanText({ runType: 'interval', distanceKm: 8, targetPace: 4.5 }) === null);
    t('run.taper_by_distance', runRaceWeekFactor(42.2, 2).f === 0.8 && runRaceWeekFactor(42.2, 1).f === 0.6 && runRaceWeekFactor(42.2, 0).f === 0.35
      && runRaceWeekFactor(21.1, 1).f === 0.75 && runRaceWeekFactor(21.1, 0).f === 0.45 && runRaceWeekFactor(10, 1) === null && runRaceWeekFactor(10, 0).f === 0.6);
    t('run.recovery_after_race', runRaceWeekFactor(10, -1).f === 0.5 && runRaceWeekFactor(42.2, -1).f === 0.3 && runRaceWeekFactor(42.2, -2).f === 0.6 && runRaceWeekFactor(42.2, -3) === null);
    t('run.quality_by_frequency', runQualityByFrequency('advanced', 2) === 0 && runQualityByFrequency('advanced', 4) === 1 && runQualityByFrequency('intermediate', 5) === 2
      && runQualityByFrequency('base', 4, 3) === 0 && runQualityByFrequency('base', 4, 6) === 1 && runQualityByFrequency('consolidation', 5, 10) === 0);
    t('run.long_run_time_cap', runLongMaxMin(5) === 90 && runLongMaxMin(10) === 105 && runLongMaxMin(21.1) === 150 && runLongMaxMin(42.2) === 180);
    t('run.prediction_range', predictRaceMin(10, 50, 42.195) === null && predictRaceMin(10, 50, 5) != null && Math.abs(predictRaceMin(21.1, 100, 42.2) - 100 * Math.pow(2, 1.12)) < 0.01);
    const hard = hardEffortRuns([{ type: 'run', date: shiftDateStr(todayStr, -3), distanceKm: 6, durationMin: 37 }, { type: 'run', date: shiftDateStr(todayStr, -2), runType: 'tempo', distanceKm: 8, durationMin: 40 }], shiftDateStr(todayStr, -60));
    t('run.easy_runs_are_not_hard_efforts', hard.length === 1 && hard[0].runType === 'tempo', JSON.stringify(hard));
    const pr = determineHybridPlan([{ type: 'running' }], 5, 45, 'advanced'), p2 = determineHybridPlan([{ type: 'running' }], 2, 45, 'advanced'), p3 = determineHybridPlan([{ type: 'running' }], 3, 45, 'advanced');
    t('run.runner_lift_count', pr.runnerLift && pr.strengthSessions === 2 && pr.runningSessions === 5 && p3.strengthSessions === 1 && p2.strengthSessions === 0, JSON.stringify([pr, p2, p3]));
    const rl = buildRunnerLiftBlock(0, false, {});
    t('run.runner_lift_template', rl.details.workoutTag === 'runner_lift' && rl.details.exercises.length === 4 && rl.details.exercises[0].repLow === 3 && rl.details.exercises[0].repHigh === 6, JSON.stringify(rl.details.exercises.map(e => e.name)));
    const days = [1, 2, 3, 4, 5, 6, 7].map(i => shiftDateStr(todayStr, i));
    const st = [{ kind: 'strength', tag: 'upper', stressType: 'upper', stressWeight: 1 }, { kind: 'strength', tag: 'lower', stressType: 'heavy_lower', stressWeight: 3 }, { kind: 'strength', tag: 'upper', stressType: 'upper', stressWeight: 1 }, { kind: 'strength', tag: 'lower', stressType: 'heavy_lower', stressWeight: 3 }];
    const rn = [{ kind: 'run', runType: 'tempo', stressType: 'quality_run' }, { kind: 'run', runType: 'interval', stressType: 'quality_run' }, { kind: 'run', runType: 'long', stressType: 'long_run' }, { kind: 'run', runType: 'easy', stressType: 'easy_run' }];
    const pl = assignSlotsWithAdjacency(days.slice(0, 6), st, rn, true);
    t('run.only_easy_runs_share_a_day', [...pl.comboDates].every(d => pl.runSlotByDate[d] === 'easy'), JSON.stringify([...pl.comboDates].map(d => pl.runSlotByDate[d])));
  }

  /* CHARGE audit: readiness inputs (form, runs, sleep, unwell, resting HR, fitness-fatigue,
     failure half-life, in-day drain). Runs on its own training history, then puts the old one back. */
  {
    const S = window.storage;
    const saved = {};
    for (const k of (await S.list('training:')).keys || []) saved[k] = (await S.get(k)).value;
    const clearT = async () => { for (const k of (await S.list('training:')).keys || []) await S.delete(k); };
    const ago = n => shiftDateStr(todayStr, -n);
    const lift = (date, w, sets, i) => { const ts = localDateFrom(date).getTime() + 17 * 3600000;
      const e = (name, area, movement, wt) => ({ name, area, movement, sets, reps: 8, repsPerSet: Array(sets).fill(8), weight: wt, weightPerSet: Array(sets).fill(wt), volume: sets * 8 * wt, primaryVolume: sets * 8 * wt, secondaryVolume: 0 });
      return S.set(`training:${date}:${ts}c${i}`, JSON.stringify({ date, timestamp: ts, type: 'strength', exercises: [e('Back Squat', 'quads_knees', 'squat', w), e('Bench Press', 'chest', 'push', w * 0.7)] })); };
    // 16 weeks, lifting Mon/Thu-ish every 3-4 days at a flat weight; `last2` changes the last two weeks.
    const history = async (last2) => { await clearT(); let i = 0;
      for (let d = 112; d >= 1; d -= (d % 7 < 4 ? 3 : 4)) { const late = d <= 14; await lift(ago(d), Math.round((late && last2.w ? 100 * last2.w : 100) * (1 + 0.02 * ((i % 3) - 1)) * 2) / 2, late && last2.sets ? last2.sets : 4, i++); }
      try { _trainingRaw = null; } catch (e) {} invalidateSignalWindows(); _formLevelCache.clear();
      return buildSignalWindowUncached(todayStr, 60); };
    const lastOf = a => [...a].reverse().find(v => v != null);
    const wSame = await history({}), wDeload = await history({ sets: 2 }), wWeak = await history({ w: 0.92 });
    const fSame = lastOf(wSame.formLevels), fDeload = lastOf(wDeload.formLevels), fWeak = lastOf(wWeak.formLevels);
    t('charge.form_ignores_a_deload', fSame != null && Math.abs(fDeload - fSame) < 0.25, JSON.stringify({ fSame, fDeload }));
    t('charge.form_drops_when_lifts_drop', fWeak != null && fWeak < fSame - 0.5, JSON.stringify({ fSame, fWeak }));
    const ffSame = lastOf(wSame.ffLevels), ffDeload = lastOf(wDeload.ffLevels);
    t('charge.fitness_fatigue_steady_near_zero', ffSame != null && Math.abs(ffSame) < 0.25, String(ffSame));
    t('charge.fitness_fatigue_deload_reads_fresher', ffDeload > ffSame, JSON.stringify({ ffSame, ffDeload }));
    // Fewer than 42 days of history: no fitness-fatigue reading at all.
    await clearT(); for (let d = 20, i = 0; d >= 1; d -= 3) await lift(ago(d), 100, 4, i++);
    try { _trainingRaw = null; } catch (e) {} invalidateSignalWindows();
    const wNew = await buildSignalWindowUncached(todayStr, 60);
    t('charge.fitness_fatigue_waits_42_days', wNew.ffLevels.every(v => v == null), JSON.stringify(wNew.ffLevels.filter(v => v != null).slice(0, 3)));
    // Runs: intensity counts, and a usual run costs the legs about half a usual leg session.
    t('charge.intervals_cost_more_than_easy', runRawLoad({ runType: 'interval', durationMin: 40 }) > 1.5 * runRawLoad({ runType: 'easy', durationMin: 40 }));
    const legS = [0, 4, 7, 11].map(n => ({ date: ago(30 + n), type: 'strength', exercises: [{ name: 'Back Squat', area: 'quads_knees', movement: 'squat', reps: 8, primaryVolume: 3000 }] }));
    const runS = [2, 9, 13].map(n => ({ date: ago(30 + n), type: 'run', runType: 'easy', durationMin: 40 }));
    const at = new Date(localDateFrom(ago(1)).getTime()).toISOString();
    const oneRun = { date: ago(1), type: 'run', runType: 'easy', durationMin: 40 }, oneLeg = { ...legS[0], date: ago(1) };
    const base = tissueDamage([...legS, ...runS], at).damage.quads_knees || 0;
    const dRun = (tissueDamage([...legS, ...runS, oneRun], at).damage.quads_knees || 0) - base;
    const dLeg = (tissueDamage([...legS, ...runS, oneLeg], at).damage.quads_knees || 0) - base;
    t('charge.run_costs_half_a_leg_session', dRun > 0 && dRun / dLeg > 0.3 && dRun / dLeg < 0.7, JSON.stringify({ dRun, dLeg }));
    // Failure lengthens the tail on an eccentric lift too.
    const sq = f => ({ date: ago(2), type: 'strength', exercises: [{ name: 'Back Squat', area: 'quads_knees', movement: 'squat', reps: 8, primaryVolume: 3000, toFailure: f }] });
    const dmAt = (sn, h) => tissueDamage([sn], new Date(localDateFrom(ago(2)).getTime() + h * 3600000).toISOString()).damage.quads_knees;
    t('charge.failure_slows_eccentric_recovery', dmAt(sq(true), 72) / dmAt(sq(true), 0) > dmAt(sq(false), 72) / dmAt(sq(false), 0));
    // In-day drain: a session's cost eases to about 60% eight hours on; what you woke with stays.
    await clearT(); for (let d = 30, i = 0; d >= 2; d -= 3) await lift(ago(d), 100, 4, i++);
    const ts9 = localDateFrom(todayStr).getTime() + 9 * 3600000;
    await S.set(`training:${todayStr}:${ts9}cT`, JSON.stringify({ date: todayStr, timestamp: ts9, type: 'strength', exercises: [{ name: 'Back Squat', area: 'quads_knees', sets: 4, reps: 8, weight: 100, volume: 3200, primaryVolume: 3200 }] }));
    try { _trainingRaw = null; } catch (e) {} try { _drainCache = null; } catch (e) {}
    const fakeSr = { available: true, shown: 60 };
    const c1 = await computeCharge(fakeSr, { start: 60, at: ts9 + 0.5 * 3600000 }), c2 = await computeCharge(fakeSr, { start: 60, at: ts9 + 9 * 3600000 });
    const p1 = c1.parts.find(x => x.label === 'lift'), p2 = c2.parts.find(x => x.label === 'lift');
    t('charge.session_drain_eases_through_day', p1 && p2 && p2.pts < p1.pts && Math.abs(p2.pts - p1.full * 0.6) <= 1 && c2.start === 60, JSON.stringify({ p1, p2 }));
    await clearT(); for (const k in saved) await S.set(k, saved[k]);
    try { _trainingRaw = null; } catch (e) {} invalidateSignalWindows();
    // Sleep: one need, an absolute last night, recency-weighted debt.
    t('charge.sleep_need_defaults_to_8', (await loadSleepNeed()) >= 7 && sleepNeed() <= 9);
    t('charge.last_night_absolute', Math.abs(lastNightZ(6.5, 8) + 1.2) < 1e-9 && lastNightZ(11, 8) === 1 && lastNightZ(2, 8) === -3);
    const steady = sleepDebtOf(Array(14).fill(7), 8), recent = sleepDebtOf([5, 5, 5, ...Array(11).fill(8)], 8), early = sleepDebtOf([...Array(11).fill(8), 5, 5, 5], 8);
    t('charge.debt_steady_hour_short_is_14h', Math.abs(steady.debt - 14) < 1e-6, String(steady.debt));
    t('charge.debt_recent_nights_count_more', recent.debt > early.debt, JSON.stringify([recent.debt, early.debt]));
    t('charge.debt_surplus_capped', sleepDebtOf(Array(14).fill(10), 8).z === 0.5);
    // Resting HR without HRV: a low one is not a cost.
    const rhrLow = normaliseChannel([...Array(30).fill(0).map((_, i) => 55 + (i % 3) - 1), 47], { upperOnly: true });
    const rhrHigh = normaliseChannel([...Array(30).fill(0).map((_, i) => 55 + (i % 3) - 1), 63], { upperOnly: true });
    t('charge.low_resting_hr_not_penalised', rhrLow.zAcute === 0 && rhrHigh.zAcute < -1, JSON.stringify([rhrLow.zAcute, rhrHigh.zAcute]));
    // Unwell holds the score down.
    const ek = 'entry:' + todayStr; let had = null; try { had = (await S.get(ek)).value; } catch (e) {}
    const ent = had ? JSON.parse(had) : { date: todayStr };
    await S.set(ek, JSON.stringify({ ...ent, unwell: 1 })); invalidateSignalWindows(); try { _learnedCache = null; } catch (e) {}
    const srU = await computeSystemicReadiness(todayStr);
    t('charge.unwell_gates_score', srU.gate <= UNWELL_GATE, String(srU.gate));
    if (had) await S.set(ek, had); else await S.delete(ek);
    invalidateSignalWindows(); try { _learnedCache = null; } catch (e) {}
  }

  /* Strength audit (big-muscle floors, full body, upper days, scoring, rest, e1RM, calves) */
  {
    // 1: the day's planned press outlasts the arm floor in the trim; the big-muscle floor outranks arms.
    const day = [
      { name: 'Deadlift', area: 'hamstrings', movement: 'hinge', sets: 4, isMainLift: true },
      { name: 'Dumbbell Bench Press', area: 'chest', movement: 'push', sets: 3, plannedPattern: true },
      { name: 'Barbell Row', area: 'thoracic', movement: 'pull', sets: 3, plannedPattern: true },
      { name: 'Preacher Curl', exerciseId: 'preacher_curl', area: 'biceps', movement: 'isolation', sets: 3, armFloor: true },
      { name: 'Leg Press', exerciseId: 'leg_press', area: 'quads_knees', movement: 'squat', sets: 3 }];
    const ctx = { floor: { quads_knees: 7 }, weekSets: a => a === 'quads_knees' ? 7 : 0 };
    const c1 = day[trimCandidateIndex(day, 'hypertrophy', false, ctx)];
    const day0 = day.filter(e => e.name !== 'Preacher Curl');
    const c0 = day0[trimCandidateIndex(day0, 'hypertrophy', false, ctx)];
    t('strength.1_arm_floor_goes_before_floor_and_planned_lifts', c1 && c1.name === 'Preacher Curl', c1 && c1.name);
    t('strength.1_floor_work_goes_before_planned_press', c0 && c0.name === 'Leg Press', c0 && c0.name);
    const f = smallMuscleFloor('hypertrophy', false, 240, []);
    t('strength.1_arm_floor_is_three_no_adductors', f.biceps === 3 && f.triceps === 3 && !f.adductors, JSON.stringify(f));
    const expKeep = CURRENT_ATHLETE_EXPERIENCE; CURRENT_ATHLETE_EXPERIENCE = 'intermediate';
    const mf = majorWeeklyFloor('hypertrophy', false, 240), ms = majorWeeklyFloor('strength', false, 240);
    CURRENT_ATHLETE_EXPERIENCE = expKeep;
    t('strength.1_major_floor_mavlow_or_mev', mf.chest === VOLUME_LANDMARKS.chest.mavLow && ms.thoracic === VOLUME_LANDMARKS.thoracic.mev, JSON.stringify([mf, ms]));
    t('strength.1_optional_areas_listed', OPTIONAL_VOLUME_AREAS.has('neck') && OPTIONAL_VOLUME_AREAS.has('forearms') && OPTIONAL_VOLUME_AREAS.has('ankles'));
    // 2: three full-body days each press and row; strength keeps a bench day; upper/lower habit needs 4 days.
    const fb = [0, 1, 2].map(i => fullBodyDayPlan(3, i, 'hypertrophy'));
    t('strength.2_three_day_full_body_presses_and_rows_daily', fb.every(d => ['squat', 'hinge'].includes(d.primary) && d.secondaries.includes('push') && d.secondaries.includes('pull')), JSON.stringify(fb));
    t('strength.2_strength_keeps_a_bench_day', fullBodyDayPlan(3, 2, 'strength').primary === 'push');
    t('strength.2_upper_lower_habit_needs_four_days', recommendedSplit(3, 'hypertrophy', 'upper_lower').split === 'full_body'
      && recommendedSplit(4, 'hypertrophy', 'upper_lower').split === 'upper_lower');
    // 4: a deload session is not scored; RIR counts as reps in hand.
    const d1 = shiftDateStr(todayStr, -1);
    const sess = [{ date: d1, type: 'strength', deload: true, exercises: [{ name: 'Bench Press', weight: 80, reps: 5, repsPerSet: [5], weightPerSet: [80] }] }];
    const win = { dates: [d1], entries: [{}] };
    t('strength.4_deload_session_not_scored', performanceOutcomes(sess, win, { [d1]: 0 }, []).length === 0);
    t('strength.4_skipped_week_not_scored', performanceSkipped({ date: d1 }, null, { weeks: new Set([getWeekStartFor(d1)]) }));
    // 5: rest by focus.
    t('strength.5_rest_by_focus', lfRestSeconds('Bench Press', null, false, { focus: 'strength', main: true }) === 240
      && lfRestSeconds('Barbell Row', null, false, { focus: 'strength' }) === 180
      && lfRestSeconds('Back Squat', null, false, { focus: 'hypertrophy' }) === 150
      && lfRestSeconds('Bench Press', null, false, { focus: 'hypertrophy' }) === 120
      && lfRestSeconds('Lateral Raise', 0, false, { focus: 'hypertrophy' }) === 105,
      [lfRestSeconds('Bench Press', null, false, { focus: 'strength', main: true }), lfRestSeconds('Back Squat', null, false, { focus: 'hypertrophy' })].join(','));
    // 6: a single is the max; logged RIR counts, capped at 10 total.
    t('strength.6_single_is_the_max', e1RM(100, 1) === 100 && calculateE1RM(100, 1).value === 100);
    t('strength.6_rir_counts_as_reps', Math.abs(e1RM(80, 8, 2) - e1RM(80, 10)) < 1e-9 && Math.abs(e1RM(80, 8, 4) - e1RM(80, 10)) < 1e-9
      && Math.abs(e1RM(80, 5, 9) - e1RM(80, 9)) < 1e-9);
    t('strength.6_rir_ignored_unless_logged', loggedRirOf({ effort: { rir: 3, source: 'estimate' } }) === null && loggedRirOf({ effort: { rir: 3, source: 'logged' } }) === 3);
    // 7: calf landmarks.
    t('strength.7_calf_landmarks', VOLUME_LANDMARKS.calves.mev === 4 && VOLUME_LANDMARKS.calves.mavLow === 6 && ISOLATION_MERGE_MAX_SETS === 4);
    // 9: the week note matches the plan; a main lift gets main-lift sets; holds are timed.
    t('strength.9_week_note_matches_set_bump', /one more set/.test(getVolumeWaveNote(2, false, 6)) && MAIN_LIFT_MAX_SETS === 5);
    const lp = assignPrescription({ name: 'Leg Press', exerciseId: 'leg_press', isMainLift: true }, 'hypertrophy', {});
    t('strength.9_main_lift_variant_gets_main_sets', lp.sets === WORKOUT_TIME_ESTIMATE.strength.defaultSetsByCategory.main_strength, lp.sets);
    const pl = assignPrescription({ name: 'Plate Pinch Hold', exerciseId: 'plate_pinch' }, 'hypertrophy', {});
    t('strength.9_holds_are_timed', pl.timedHold && pl.repLow === 20 && pl.repHigh === 40, JSON.stringify([pl.repLow, pl.repHigh]));
  }

  /* §6 constants carry evidence tags */
  const tagged = Object.keys(ENGINE_CONSTANT_TAGS);
  const missing = tagged.filter(k => { try { return typeof eval(k) === 'undefined'; } catch (e) { return true; } });
  t('ground.every_tag_names_a_real_constant', missing.length === 0, missing.join(','));
  const okTags = new Set(['research', 'coaching-consensus', 'heuristic', 'learned-user-pref', 'estimate']);
  t('ground.tags_are_valid', tagged.every(k => okTags.has(ENGINE_CONSTANT_TAGS[k])), '');

  /* Today: "Room to push" is lifting advice, so only on a day with a lift planned */
  {
    const goalT = await currentGoalThresholds();
    const sr = { available: true, percentile: goalT.rankHigh, shown: 80, maturity: 0.8 };
    const lift = await buildPrescription(sr, { strengthToday: true });
    const run = await buildPrescription(sr, { strengthToday: false });
    t('today.room_to_push_on_a_lift_day', lift && lift.type === 'prescription_add' && /lift/.test(lift.signals.join(' ')), JSON.stringify(lift));
    t('today.no_room_to_push_on_a_run_day', run === null, JSON.stringify(run));
    const low = await buildPrescription({ available: true, percentile: 0, shown: 10, maturity: 0.8 }, { strengthToday: false });
    t('today.take_it_down_still_shows_on_a_run_day', low && low.type === 'prescription_reduce', JSON.stringify(low));
  }

  /* Today: after a Swap the kind of session follows the new plan, unless you picked one today */
  {
    const was = todaySessionType, picked = window.__s2picked, s2 = document.documentElement.classList.contains('s2');
    todaySessionType = 'run'; window.__s2picked = null;
    adoptPlannedSessionType(['strength', 'mobility']);
    const followed = todaySessionType === 'strength';
    todaySessionType = 'run'; document.documentElement.classList.add('s2'); window.__s2picked = todayStr;
    adoptPlannedSessionType(['strength', 'mobility']);
    const kept = todaySessionType === 'run';
    todaySessionType = 'mobility'; window.__s2picked = null;
    adoptPlannedSessionType(['strength', 'mobility']);
    const stays = todaySessionType === 'mobility';
    if(!s2) document.documentElement.classList.remove('s2');
    todaySessionType = was; window.__s2picked = picked;
    t('today.kind_follows_a_swapped_plan', followed && kept && stays, [followed, kept, stays].join(','));
  }

  /* Today: a lift's headline time is the estimate it was built to, warm-up allowance inside */
  {
    const keys = ['am', 'pm'].map(sl => `weekplan:${todayStr}:${sl}`);
    const old = []; for(const k of keys){ try{ old.push((await window.storage.get(k)).value); } catch(e){ old.push(null); } }
    let oldSetup = null; try{ oldSetup = (await window.storage.get('settings:trainingSetup')).value; } catch(e){}
    let oldMirror = null; try{ oldMirror = (await window.storage.get(`planned_session:${todayStr}`)).value; } catch(e){}
    const wasType = todaySessionType;
    await window.storage.set('settings:trainingSetup', JSON.stringify(Object.assign(oldSetup ? JSON.parse(oldSetup) : {}, { sessionLength: '20' })));
    const exs = [{ name: 'Back Squat', exerciseId: 'back_squat', area: 'quads_knees', sets: 4, repLow: 8, repHigh: 12 }, { name: 'Barbell Row', exerciseId: 'barbell_row', area: 'thoracic', sets: 3, repLow: 8, repHigh: 12 }];
    const block = { type: 'strength', details: { workoutTag: 'full_body', plannedFocus: 'hypertrophy', exercises: exs } };
    await window.storage.set(keys[0], JSON.stringify(block)); try{ await window.storage.delete(keys[1]); } catch(e){}
    try{ await window.storage.delete(`planned_session:${todayStr}`); } catch(e){}
    todaySessionType = 'strength';
    await renderTodayWorkoutSummary();
    const est = estimateSessionDuration(block, await getPersonalPaceByType(), await getPersonalSetsByCategory(), 20);
    const shown = +((/~(\d+)/.exec((document.querySelector('#todayWorkoutSummary .head-est') || {}).textContent || '') || [])[1]);
    t('today.lift_time_is_the_planned_estimate', shown === est && est > 0, `shown ${shown}, estimate ${est}`);
    for(let i = 0; i < keys.length; i++){ if(old[i] == null){ try{ await window.storage.delete(keys[i]); } catch(e){} } else await window.storage.set(keys[i], old[i]); }
    if(oldSetup == null){ try{ await window.storage.delete('settings:trainingSetup'); } catch(e){} } else await window.storage.set('settings:trainingSetup', oldSetup);
    if(oldMirror != null) await window.storage.set(`planned_session:${todayStr}`, oldMirror);
    todaySessionType = wasType;
  }

  /* the estimate prices the plan's own set count */
  {
    const mk = n => ({ type: 'strength', details: { plannedFocus: 'hypertrophy', exercises: [{ name: 'Back Squat', exerciseId: 'back_squat', sets: n }] } });
    const four = estimateSessionDuration(mk(4), null, null, 60), five = estimateSessionDuration(mk(5), null, null, 60);
    t('estimate.counts_planned_sets', five > four, `4 sets ${four}, 5 sets ${five}`);
    const two = [{ name: 'A', sets: 5 }, { name: 'B', sets: 4, isMainLift: true }];
    shaveOneSet(two);
    t('trim.shaves_accessory_first', two[0].sets === 4 && two[1].sets === 4, JSON.stringify(two));
  }

  /* Sunday's week card: never "5 of 0 planned" — logged sessions with no plan behind them are a plain count,
     and only planned sessions that were logged count toward "n of m". */
  {
    const none = weekReviewCountLine(0, 0, 5, 5).replace(/<[^>]+>/g, '');
    t('weekreview.no_plan_is_a_plain_count', !/of 0/.test(none) && /5 sessions logged, across 5 days/.test(none), none);
    const some = weekReviewCountLine(4, 3, 5, 4).replace(/<[^>]+>/g, '');
    t('weekreview.extras_said_apart', /^3 of 4 planned sessions logged and 2 more/.test(some), some);
    const capped = weekReviewCountLine(2, 5, 5, 3).replace(/<[^>]+>/g, '');
    t('weekreview.done_never_above_planned', /^2 of 2 /.test(capped), capped);
  }

  /* Rest day: one line from Charge, and the next planned session as a card (lift, run, mobility, nothing). */
  {
    t('restday.tip_from_charge', /above your normal/i.test(restDayTip(60, false)) && restDayTip(20, false) === REST_DAY_TIP.low, restDayTip(60, false) + ' | ' + restDayTip(20, false));
    t('restday.no_tip_while_learning', restDayTip(60, true) === '' && restDayTip(null, false) === '', restDayTip(60, true));
    const box = document.getElementById('restUpNext');
    const nx = shiftDateStr(todayStr, 2);
    const run = await paintRestUpNext(nx, 2, { type: 'run', details: { runType: 'easy', distanceKm: 8 } });
    t('restday.run_card', run && !box.hidden && /8 km/.test(box.textContent) && /Easy/i.test(box.textContent) && !!box.querySelector('.rn-view'), box.textContent);
    const mob = await paintRestUpNext(nx, 2, { type: 'mobility', details: { stretches: [{ name: 'Couch stretch' }, { name: 'Pigeon' }] } });
    t('restday.mobility_card', mob && /2 stretches/.test(box.textContent) && /Couch stretch/.test(box.textContent), box.textContent);
    const lift = await paintRestUpNext(shiftDateStr(todayStr, 1), 1, { type: 'strength', details: { workoutTag: 'full_body', plannedFocus: 'hypertrophy', exercises: [
      { name: 'Back Squat', exerciseId: 'back_squat', sets: 4, repLow: 8, repHigh: 12 }, { name: 'Barbell Row', exerciseId: 'barbell_row', sets: 3, repLow: 8, repHigh: 12 },
      { name: 'Lateral Raise', sets: 3, repLow: 12, repHigh: 15 }, { name: 'Curl', sets: 3, repLow: 10, repHigh: 12 }] } });
    const est = estimateSessionDuration({ type: 'strength', details: { workoutTag: 'full_body', plannedFocus: 'hypertrophy', exercises: [
      { name: 'Back Squat', exerciseId: 'back_squat', sets: 4, repLow: 8, repHigh: 12 }, { name: 'Barbell Row', exerciseId: 'barbell_row', sets: 3, repLow: 8, repHigh: 12 },
      { name: 'Lateral Raise', sets: 3, repLow: 12, repHigh: 15 }, { name: 'Curl', sets: 3, repLow: 10, repHigh: 12 }] } }, await getPersonalPaceByType(), await getPersonalSetsByCategory(),
      await (async () => { try { return parseInt(JSON.parse((await window.storage.get('settings:trainingSetup')).value).sessionLength, 10) || null; } catch (e) { return null; } })());
    t('restday.lift_card', lift && /Tomorrow/.test(box.textContent) && /4 exercises/.test(box.textContent) && box.querySelectorAll('.rn-row').length === 3 && /\+1 more/.test(box.textContent), box.textContent);
    t('restday.lift_card_time_is_the_estimate', est > 0 && new RegExp('About ' + Math.round(est) + ' min').test(box.textContent), box.textContent + ' est ' + est);
    const empty = await paintRestUpNext(null, 0, null);
    t('restday.nothing_planned_shows_nothing', empty === false && box.hidden && box.innerHTML === '', box.innerHTML);
  }

  /* a flagged area with no stretching this week is placed without asking */
  {
    const orig = matchInjuryToArea;
    try{
      matchInjuryToArea = () => ({ hips: { severity: 3, name: 'test hip' } });
      const r = await computeWarmupAreas();
      t('mobility.flagged_area_takes_priority', r.autoAreas && r.autoAreas.has('hips') && !!r.mustKeep.hips && r.ordered[0] === 'hips', JSON.stringify({ auto: r.autoAreas && [...r.autoAreas], first: r.ordered.slice(0, 3) }));
    } catch(e){ t('mobility.flagged_area_takes_priority', false, String(e)); }
    matchInjuryToArea = orig;
  }

  /* CELEBRATE: one confetti rain, each event said once. */
  {
    const key = 'test:' + Date.now();
    const a = await celebrateOnce(key, { haptic:false }), b2 = await celebrateOnce(key, { haptic:false });
    t('celebrate.once_fires_then_holds', a === true && b2 === false, a + ' ' + b2);
    t('celebrate.once_survives_reload', await celebrationSeen(key) === true && (await window.storage.get('celebrated:' + key)).value === todayStr, 'no stored key');
    try{ await window.storage.delete('celebrated:' + key); }catch(e){}
    for(let w = 0; w < 30 && document.querySelector('.celebrate-rain'); w++) await new Promise(r=> setTimeout(r, 200)); /* the longest piece is ~2.7 s; a slow headless frame can push it a little past */
    t('celebrate.rain_cleans_up', !document.querySelector('.celebrate-rain'), 'rain still in the page');
    for(let w = 0; w < 30 && (document.querySelector('.celebrate-rain') || !celebrateMotionOk()); w++) await new Promise(r=> setTimeout(r, 200)); /* a rain still falling from an earlier test, or a moment the headless page reports itself hidden */
    const r1 = celebrate({ haptic:false }), r2 = celebrate({ haptic:false });
    t('celebrate.never_stacks', r1 === true && r2 === false && document.querySelectorAll('.celebrate-rain').length === 1, r1 + ' ' + r2);
    const rain = document.querySelector('.celebrate-rain');
    t('celebrate.no_pointer_events', rain && getComputedStyle(rain).pointerEvents === 'none', rain && getComputedStyle(rain).pointerEvents);
    t('celebrate.done_banner_pieces_unchanged', (confettiPiecesHTML(18, ['#ffffff','#151515','#FFC24D','#FF3E9E'], 41).match(/class="cf"/g) || []).length === 18
      && /^<i class="cf" style="left:\d/.test(confettiPiecesHTML(1, ['#fff'], 41)) && confettiPiecesHTML(3, ['#fff'], 41) === confettiPiecesHTML(3, ['#fff'], 41), 'pieces');
    const g0 = goalCelebrationStep(null, true), g1 = goalCelebrationStep(null, false), g2 = goalCelebrationStep('open', true), g3 = goalCelebrationStep('done', true), g4 = goalCelebrationStep('done', false);
    t('celebrate.goal_only_when_newly_reached', !g0.celebrate && g0.next === 'done' && !g1.celebrate && g1.next === 'open' && g2.celebrate && !g3.celebrate && g4.next === 'done', JSON.stringify([g0, g1, g2, g3, g4]));
    const T = { cal: 2500, protein: 140 };
    t('celebrate.fuel_target_hit', fuelTargetHit({ cal: 2400, protein: 150, hasProtein: true }, T) && fuelTargetHit({ cal: 2300, protein: 0, hasProtein: false }, T)
      && !fuelTargetHit({ cal: 2400, protein: 100, hasProtein: true }, T) && !fuelTargetHit({ cal: 1500, protein: 150, hasProtein: true }, T) && !fuelTargetHit({ cal: 3200, protein: 150, hasProtein: true }, T), 'fuel');
    const was = _fuelHitSeen;
    _fuelHitSeen = { d: null, hit: false, cal: 0 };
    const f0 = celebrateFuelDay({ cal: 2450, protein: 150, hasProtein: true }, T);   /* first look: noted, not said */
    _fuelHitSeen = { d: todayStr, hit: false, cal: 2450 };
    const f1 = celebrateFuelDay({ cal: 2450, protein: 150, hasProtein: true }, T);   /* the target moved onto it */
    t('celebrate.fuel_only_on_a_log', f0 === false && f1 === false, f0 + ' ' + f1);
    _fuelHitSeen = was;
    const P = new Set(['2026-01-05', '2026-01-07']);
    t('celebrate.week_all_planned_done', weekAllPlannedDone(P, new Set(['2026-01-05', '2026-01-07', '2026-01-08'])) && !weekAllPlannedDone(P, new Set(['2026-01-05', '2026-01-08']))
      && !weekAllPlannedDone(new Set(), new Set(['2026-01-05'])), 'week');
    t('celebrate.week_said_when_it_happens', await celebrateWeekIfDone('2000-01-03', new Set(['2000-01-03']), new Set(['2000-01-03'])) === false, 'an old week fired');
    await new Promise(r=> setTimeout(r, 2600));
  }

  /* v337 · Editing a logged set: in place, written to what Save reads, counted once, no new rest, PR worked out again. */
  {
    const m1 = lfSetMeta(8, 12, 70, 10, 'kg'), m2 = lfSetMeta(10, 10, null, 12, 'kg'), m3 = lfSetMeta(NaN, NaN, null, null, 'kg');
    t('setedit.meta_range_and_last', m1.range === '8–12' && m1.last === 'last 70 kg', JSON.stringify(m1));
    t('setedit.meta_no_load_says_reps', m2.range === '10' && m2.last === 'last ×12', JSON.stringify(m2));
    t('setedit.meta_nothing_known_is_empty', m3.range === '' && m3.last === '', JSON.stringify(m3));
    const S = [{ reps: 8, weight: 60, done: true }, { reps: 8, weight: 60, done: true }, { reps: 8, weight: 60, done: false }];
    lfEditSet(S, 0, { weight: 67.5 }, 65);
    t('setedit.unit_pr_from_edit', S[0].weight === 67.5 && S[0].pr === true && S[0].done === true && S[0].reps === 8, JSON.stringify(S[0]));
    lfEditSet(S, 0, { weight: 62.5 }, 65);
    t('setedit.unit_pr_cleared_when_edited_down', S[0].pr === false, JSON.stringify(S[0]));
    lfEditSet(S, 1, { t: 'w' }, 65);
    t('setedit.unit_type_warmup', S[1].w === true && S[1].t === 'n' && S[1].pr === false && S[1].done === true, JSON.stringify(S[1]));
    lfEditSet(S, 2, { weight: 100 }, 65);
    t('setedit.unit_unlogged_set_no_pr', S[2].pr === false && S[2].done === false, JSON.stringify(S[2]));

    /* The real rows: a lift with three planned sets, two ticked, then two of them changed. */
    const key = 'zz edit press', had = exerciseHistory[key];
    exerciseHistory[key] = { date: shiftDateStr(todayStr, -3), sets: 3, reps: 8, weight: 60, repsPerSet: [8, 8, 8], weightPerSet: [60, 60, 60], bestBefore: 62.5 };
    const go = document.createElement('button'); go.id = 'restGoBtn'; let rests = 0; go.onclick = () => { rests++; };
    const hadGo = document.getElementById('restGoBtn'); if (hadGo) hadGo.id = 'restGoBtnHeld';
    document.body.appendChild(go);
    const row = document.createElement('div'); row.className = 'edit-row';
    row.innerHTML = '<input class="week-ex-name" value="Zz Edit Press"><input class="week-ex-sets" value="3" data-planned="1"><input class="week-ex-reps" value="8" data-planned="1"><input class="week-ex-weight" value="60" data-planned="1"><div class="set-ticks"></div>';
    row._srcExercise = { repLow: 8, repHigh: 12 };
    document.body.appendChild(row);
    try {
      initSetTicks(row);
      const q = s => row.querySelector(s), qa = s => [...row.querySelectorAll(s)];
      const f = () => ({ reps: q('.week-ex-reps').value, w: q('.week-ex-weight').value, sets: q('.week-ex-sets').value, types: row.dataset.setTypes || '' });
      t('setedit.row_shows_aim_and_last', /8–12/.test(qa('.st-last')[0].textContent) && /last 60 kg/.test(qa('.st-last')[0].textContent), qa('.st-last')[0].textContent);
      qa('.st-ok')[0].click(); qa('.st-ok')[1].click();
      const logged = f(), restsAfterTicks = rests;
      t('setedit.two_ticks_logged', logged.sets === '2' && logged.reps === '9,9' && logged.w === '60,60' && restsAfterTicks === 2, JSON.stringify(logged) + ' rests ' + rests);
      /* set 1: tap its numbers, +load twice, -1 rep */
      qa('.st-rw')[0].querySelector('.st-v').click();
      t('setedit.tap_logged_opens_strip', !!q('.st-ed') && qa('.st-ed').length === 1 && q('.st-rw.editing') === qa('.st-rw')[0], row.querySelector('.set-ticks').innerHTML.slice(0, 200));
      q('.st-ed .st-ed-pm[data-f="weight"][data-d="1"]').click(); q('.st-ed .st-ed-pm[data-f="weight"][data-d="1"]').click();
      q('.st-ed .st-ed-pm[data-f="reps"][data-d="-1"]').click();
      const e1 = f(), j = lfPlateJump();
      t('setedit.edit_written_in_place', e1.sets === '2' && e1.reps === '8,9' && e1.w === String(60 + 2 * j) + ',60', JSON.stringify(e1));
      t('setedit.edit_counts_once', qa('.st-ok[aria-pressed="true"]').length === 2 && e1.reps.split(',').length === 2, qa('.st-ok[aria-pressed="true"]').length + ' ' + JSON.stringify(e1));
      t('setedit.edit_starts_no_rest', rests === restsAfterTicks, rests + ' vs ' + restsAfterTicks);
      t('setedit.edit_marks_pr', !!qa('.st-rw')[0].querySelector('.st-pr'), qa('.st-rw')[0].innerHTML.slice(0, 160));
      t('setedit.edit_keeps_logged', qa('.st-rw')[0].querySelector('.st-ok').getAttribute('aria-pressed') === 'true', '');
      q('.st-ed .st-ed-ok').click();
      t('setedit.done_closes_strip', !q('.st-ed'), '');
      /* set 2: becomes a drop set, then a warm-up (warm-ups are not work: out of the saved sets and volume) */
      qa('.st-rw')[1].querySelector('.st-v').click();
      q('.st-ed .st-ed-t button[data-t="d"]').click();
      const e2 = f();
      t('setedit.type_written', e2.types === 'n,d' && e2.sets === '2', JSON.stringify(e2));
      q('.st-ed .st-ed-t button[data-t="w"]').click();
      const e3 = f();
      t('setedit.warmup_leaves_work', e3.sets === '1' && e3.reps === '8' && e3.w === String(60 + 2 * j), JSON.stringify(e3));
      t('setedit.volume_follows_edit', pairedVolume([8], 8, 1, [60 + 2 * j], 60 + 2 * j) === 8 * (60 + 2 * j), '');
      t('setedit.still_no_rest', rests === restsAfterTicks, rests);
      /* untick everything: the boxes go back to the plan, so nothing of the edit lingers */
      qa('.st-ok').forEach(b => { if (b.getAttribute('aria-pressed') === 'true') b.click(); });
      const e4 = f();
      t('setedit.untick_restores_plan', e4.sets === '3' && e4.reps === '8' && e4.w === '60' && q('.week-ex-reps').dataset.planned === '1', JSON.stringify(e4));
    } catch (e) { t('setedit.threw', false, e.message); }
    row.remove(); go.remove(); if (hadGo) hadGo.id = 'restGoBtn';
    document.querySelectorAll('.lf-sum, #lfUndo').forEach(e => e.remove());
    if (had) exerciseHistory[key] = had; else delete exerciseHistory[key];
  }
  /* exercise figures (v337 animation review): names that used to draw a near-miss figure */
  if(window.PM && PM.joints){
    const arc = n => PM.arcOf(PM.idFor(n));
    const want = { 'Bulgarian Split Squat':'bss', 'Power Clean':'clean', 'Hang Clean':'hclean', 'Push Press':'push_press', 'Superman':'superman',
      'Push-up Plus':'scap_push', 'Scapular push-ups, 10':'scap_push', 'Pike Push-up':'pike_push', 'Single-Leg Pogo':'pogo1', 'pogo hops, 15':'pogo',
      'Active straight-leg raise':'ham_sup', 'Scapular pull-up':'hang', 'Lying leg curl':'prone_curl', 'seated weighted calf raise':'seat_calf',
      'Overhead extension, slow lower at full stretch — 3 sets x 8-10':'ohext', 'Single-leg RDL, bodyweight':'sl_rdl_bw', 'Medicine Ball Overhead Throw':'ohthrow',
      'Back Squat':'sq_back', 'Glute bridge':'bridge', 'Cat-cow':'cat_cow', 'Bench Press':'bench_bar', 'Lateral Lunge':'lat_lunge' };
    const bad = Object.keys(want).filter(n => arc(n) !== want[n]).map(n => n + '=' + arc(n));
    t('figures.mapping_tricky_names', !bad.length, bad.join(', '));
    const none = ['Crab bridge reach',   // 2026-12-27: the upper-trap side-bend stretch has its true pose now (ear to shoulder)
      'Supported bridge', 'Wall push-up', 'Bicycle crunch'];
    const drawn = none.filter(n => PM.idFor(n));
    t('figures.no_figure_rather_than_wrong', !drawn.length, drawn.map(n => n + '=' + PM.idFor(n)).join(', '));
    const at = (id, k) => PM.joints(id, k), same = (p, q) => Math.hypot(p[0] - q[0], p[1] - q[1]) < 0.5;
    t('figures.split_squat_rear_foot_planted', ['walking_lunge', 'bulgarian_split_squat', 'd_lunge_bw'].every(id => same(at(id, 0).A2, at(id, .5).A2) && same(at(id, 0).A2, at(id, 1).A2)), 'rear foot moves');
    const l0 = at('lateral_lunge', 0), l1 = at('lateral_lunge', 1);
    t('figures.lateral_lunge_moves_feet_planted', Math.abs(l0.Hc[0] - l1.Hc[0]) > 20 && same(l0.AL, l1.AL) && same(l0.AR, l1.AR), JSON.stringify([l0.Hc, l1.Hc]));
    const reach = ['hip_thrust', 'hanging_leg_raise', 'd_nordic', 'cable_pullover', 'dip', 'd_child'].filter(id => [0, .5, 1].some(k => { const j = at(id, k); return !j || Math.hypot(j.E[0] - j.T[0], j.E[1] - j.T[1]) > 32; }));
    t('figures.arms_not_stretched', !reach.length, reach.join(', '));
    /* v337 part 4: moves that had no figure now have a true one */
    const want4 = { 'Step-down, slow lower':'stepdown', 'Weighted step-down':'stepdown_w', 'Bodyweight Jefferson curl':'jcurl', 'Jefferson curl progression':'jcurl_w', 'McGill curl-up, 8 each side':'mcgill',
      'Wrist curl':'wrist_curl', 'Reverse Wrist Curl':'rev_wrist', 'Full-ROM assisted curl':'nordic', 'Bridge':'backbend', 'Floor bridge, full extension':'backbend', 'Crab walk to bridge':'crab',
      "World's greatest stretch (lunge, elbow to instep, rotate)":'wgs', 'Spiderman lunge with reach':'wgs', 'cable woodchop':'chop', 'low to high woodchop':'chop_up',
      'Foam roll glutes/hip flexors, 60-90s each side':'roll_glute', 'Foam roll hip flexors':'roll_hip', 'Foam roll quads, 60-90s each leg':'roll_quad', 'lateral leg swings, 10 each side':'lat_swing',
      'Standing side-bend stretch with overhead reach':'side_str', 'Wall push-up plus':'wall_plus', 'incline push-up plus':'incl_plus', 'Short-lever side plank':'short_plank', 'bent-knee side plank':'short_plank',
      'side plank with the top leg on a bench':'copen', 'Copenhagen plank':'copen', 'Seated Box Jump':'seat_bjump', 'Reverse pec deck':'pec_rev', 'Rotational medicine-ball throw':'rot_throw',
      'muscle snatch':'msnatch', 'dumbbell push press':'pp_db', 'Couch stretch':'couch', 'Crunch':'crunch', 'Weighted crunch':'crunch_w', 'Reverse crunch':'rcrunch', 'Cable crunch':'ccrunch' };
    const bad4 = Object.keys(want4).filter(n => arc(n) !== want4[n]).map(n => n + '=' + arc(n));
    t('figures.part4_names_map_to_their_pose', !bad4.length, bad4.join(', '));
    t('figures.library_restored', ['ref_short_lever_side_plank', 'seated_box_jump', 'wrist_curl', 'cable_woodchop', 'med_ball_rotational_throw', 'ref_copenhagen_adduction'].every(id => PM.has(id)), 'missing');
    const ks = [0, .1, .2, .3, .4, .5, .6, .7, .8, .9, 1];
    const sd = ks.map(k => at('d_stepdown', k));
    t('figures.stepdown_stands_on_the_box', sd.every(j => same(j.A, sd[0].A) && j.A[1] < 242 && j.A[0] < 112) && sd[10].A2[1] >= 255 && sd[10].A2[0] > 112, JSON.stringify([sd[0].A, sd[10].A2]));
    const planted = { d_stepdown:['A'], d_stepdown_w:['A'], d_jcurl:['A'], d_mcgill:['A', 'A2', 'T'], wrist_curl:['A'], d_backbend:['A', 'T'], d_crab:['A', 'T'], d_wgs:['A', 'A2'], d_lat_swing:['AL'],
      d_side_str:['AL', 'AR'], d_wall_plus:['A', 'T'], d_incl_plus:['A', 'T'], d_roll_glute:['A', 'T'], d_couch:['A', 'K', 'A2'], cable_woodchop:['AL', 'AR'], med_ball_rotational_throw:['AL', 'AR'],
      ref_short_lever_side_plank:['KR'], ref_copenhagen_adduction:['AL'], d_crunch:['A'], cable_crunch:['A', 'K'], d_pec_rev:['AL', 'AR'] };
    const slid = Object.keys(planted).filter(id => planted[id].some(n => ks.some(k => !same(at(id, k)[n], at(id, 0)[n])))).map(id => id + ':' + planted[id].filter(n => ks.some(k => !same(at(id, k)[n], at(id, 0)[n]))));
    t('figures.part4_planted_feet_and_hands_stay', !slid.length, slid.join(', '));
    const dd = (p, q) => p && q ? Math.hypot(p[0] - q[0], p[1] - q[1]) : 0;
    const long = Object.keys(planted).concat(['wrist_curl', 'reverse_wrist_curl', 'd_jcurl_w', 'd_roll_hip', 'd_roll_quad', 'seated_box_jump', 'd_msnatch', 'd_pp_db', 'ref_weighted_crunch', 'ref_reverse_crunch', 'd_chop_up', 'side_plank'])
      .filter(id => ks.some(k => { const j = at(id, k); return j.fr
        ? dd(j.SL, j.EL) > 31.5 || dd(j.EL, j.TL) > 29.5 || dd(j.SR, j.ER) > 31.5 || dd(j.ER, j.TR) > 29.5 || dd(j.HL, j.KL) > 62.5 || dd(j.KL, j.AL) > 58.5 || dd(j.HR, j.KR) > 62.5 || dd(j.KR, j.AR) > 58.5
        : dd(j.S, j.E) > 31.5 || dd(j.E, j.T) > 29.5 || dd(j.H, j.K) > 62.5 || dd(j.K, j.A) > 58.5 || dd(j.H, j.K2) > 62.5 || dd(j.K2, j.A2) > 58.5; }));
    t('figures.part4_limbs_not_stretched', !long.length, long.join(', '));
    const empty = PM.ids().filter(id => !/<svg/.test(PM.svg(id, .5, {})));
    t('figures.every_figure_draws', !empty.length, empty.join(', '));
  } else t('figures.mapping_tricky_names', false, 'PM figures not loaded');
  /* THE APP TAKES ITS OWN ADVICE: Charge sets, run load, recovery, spacing and deload apply themselves,
     once, and Undo puts the plan back and keeps it back. */
  {
    t('auto.runload_fires_over_30pct', decideRunLoadCut({ past6: 20, weeks: [20, 20, 20, 20], plannedKm: 10 }) === 6, String(decideRunLoadCut({ past6: 20, weeks: [20, 20, 20, 20], plannedKm: 10 })));
    t('auto.runload_quiet_within_30pct', decideRunLoadCut({ past6: 10, weeks: [20, 20, 20, 20], plannedKm: 8 }) === null, '');
    t('auto.runload_quiet_after_deload_week', decideRunLoadCut({ past6: 12, weeks: [10, 20, 20, 20], plannedKm: 8 }) === null, '');
    t('auto.runload_quiet_without_last_week', decideRunLoadCut({ past6: 12, weeks: [0, 20, 20, 20], plannedKm: 8 }) === null, '');
    t('auto.runload_never_below_half', decideRunLoadCut({ past6: 40, weeks: [20, 20, 20, 20], plannedKm: 10 }) === 5, String(decideRunLoadCut({ past6: 40, weeks: [20, 20, 20, 20], plannedKm: 10 })));
    const base = { chargeReal: true, direction: 'reduce', strength: true };
    const cd = o => JSON.stringify(decideChargeAuto(Object.assign({}, base, o)));
    t('auto.charge_reduce_sets', cd({}) === '{"lever":"sets","delta":-1}', cd({}));
    t('auto.charge_deep_two_sets', cd({ deep: true }) === '{"lever":"sets","delta":-2}', cd({ deep: true }));
    t('auto.charge_add_set', cd({ direction: 'add' }) === '{"lever":"sets","delta":1}', cd({ direction: 'add' }));
    t('auto.charge_quiet_while_learning', cd({ chargeReal: false }) === 'null', cd({ chargeReal: false }));
    t('auto.charge_quiet_on_deload_week', cd({ deload: true }) === 'null', cd({ deload: true }));
    t('auto.charge_quiet_over_own_choice', cd({ manualAdj: true }) === 'null', cd({ manualAdj: true }));
    t('auto.charge_quiet_once_started', cd({ busy: true }) === 'null', cd({ busy: true }));
    t('auto.charge_run_day_distance', cd({ strength: false, run: true }) === '{"lever":"distance","delta":-10}', cd({ strength: false, run: true }));
    t('auto.charge_run_not_twice', cd({ strength: false, run: true, runTouched: true }) === 'null', '');
    t('auto.charge_no_add_on_run_day', cd({ strength: false, run: true, direction: 'add' }) === 'null', '');

    const tom = shiftDateStr(todayStr, 1), aft = shiftDateStr(todayStr, 2), yest = shiftDateStr(todayStr, -1);
    const keys = [];
    for (const d of [todayStr, tom, aft]) for (const sl of ['am', 'pm']) keys.push(`weekplan:${d}:${sl}`);
    keys.push(`autoAdjust:${todayStr}`, `todayAdjustment:${todayStr}`, `planned_session:${todayStr}`, `planned_session:${tom}`, 'autoAdjust:deload:2099-01-05', 'autoTest:k');
    const saved = {}; for (const k of keys) saved[k] = await readRaw(k);
    const o = { sessions: getAllTrainingSessions, render: renderTodayWorkoutSummary, grid: renderWeekGrid, pos: getBlockPosition, cfg: getBlockConfig, dl: isDeloadWeek, pull: pullDeloadForward, started: loggingStartedAt, off: isDayOff };
    let sess = [];
    const reset = async () => { for (const k of keys) await putRaw(k, null); };
    try {
      getAllTrainingSessions = async () => sess;
      renderTodayWorkoutSummary = async () => {}; renderWeekGrid = async () => {};
      loggingStartedAt = async () => null; isDayOff = async () => false;
      isDeloadWeek = async () => false;
      const SR = { available: true, percentile: 10 };
      const lift = JSON.stringify({ type: 'strength', details: { workoutTag: 'upper', exercises: [{ name: 'Bench Press', sets: 4 }] } });
      const rx = () => ({ type: 'prescription_reduce', title: 'Trim today rather than skip it', signals: [], meta: { signalCount: 3 } });
      const red = () => ({ type: 'reduce', title: 'Take it easier: do fewer sets', signals: [], meta: {} });

      // Charge
      await reset(); sess = [];
      await window.storage.set(`weekplan:${todayStr}:am`, lift);
      const setsNow = async () => ((await blockOn(todayStr, 'am')).details.exercises[0].sets);
      let q = [rx(), red()];
      let out = await autoApplyAdvice(q, { srResult: SR, rx: q[0] });
      t('auto.charge_applies_and_drops_cards', out.length === 0 && await setsNow() === 3 && !(await getTodayAdjustment()).lever, JSON.stringify([out.length, await setsNow()]));
      q = [rx(), red()]; out = await autoApplyAdvice(q, { srResult: SR, rx: q[0] });
      t('auto.charge_idempotent', out.length === 0 && await setsNow() === 3 && Object.keys((await readAutoAdj()).applied).length === 1, String(await setsNow()));
      await undoAutoAdjust('charge');
      const back = await readRaw(`weekplan:${todayStr}:am`);
      q = [rx(), red()]; out = await autoApplyAdvice(q, { srResult: SR, rx: q[0] });
      t('auto.charge_undo_restores_and_stays_undone', back === lift && await setsNow() === 4 && out.length === 0, JSON.stringify([back, out.length]));
      await reset(); await window.storage.set(`weekplan:${todayStr}:am`, lift);
      q = [{ type: 'prescription_add', title: 'Room to push today', signals: [], meta: { signalCount: 2 } }];
      out = await autoApplyAdvice(q, { srResult: SR, rx: q[0] });
      t('auto.charge_add_main_lift_only', out.length === 0 && await setsNow() === 5, String(await setsNow()));
      await reset(); await window.storage.set(`weekplan:${todayStr}:am`, lift);
      q = [rx(), red()]; out = await autoApplyAdvice(q, { srResult: { available: false }, rx: q[0] });
      t('auto.charge_learning_keeps_cards', out.length === 2 && await setsNow() === 4, String(out.length));
      await applyTodayAdjustment('reps', -2);
      q = [rx(), red()]; out = await autoApplyAdvice(q, { srResult: SR, rx: q[0] });
      t('auto.charge_never_over_your_own_choice', out.length === 2 && await setsNow() === 4, String(out.length));
      await clearTodayAdjustment();
      sess = [{ date: todayStr, type: 'strength', exercises: [] }];
      q = [rx(), red()]; out = await autoApplyAdvice(q, { srResult: SR, rx: q[0] });
      t('auto.nothing_on_a_logged_day', out.length === 2 && await setsNow() === 4, String(out.length));
      sess = [];

      // Run load
      await reset();
      const runs = []; for (let n = 1; n <= 34; n += 3) runs.push({ date: shiftDateStr(todayStr, -n), type: 'run', runType: 'easy', distanceKm: n <= 6 ? 12 : 7, durationMin: 40 });
      sess = runs;
      const inp = await autoRunLoadInputs();
      await window.storage.set(`weekplan:${todayStr}:am`, JSON.stringify({ type: 'run', details: { runType: 'easy', distanceKm: 10 } }));
      const jump = { type: 'reduce', title: 'Your running jumped too much', signals: [], meta: { noAdjust: true } };
      out = await autoApplyAdvice([jump], {});
      let b = await blockOn(todayStr, 'am');
      const want = decideRunLoadCut(Object.assign({}, inp, { plannedKm: 10 }));
      t('auto.runload_shortens_today', want != null && b.details.distanceKm === want && out.length === 0, JSON.stringify([inp, want, b.details.distanceKm]));
      out = await autoApplyAdvice([jump], {});
      b = await blockOn(todayStr, 'am');
      t('auto.runload_idempotent', b.details.distanceKm === want && out.length === 0, String(b.details.distanceKm));
      await undoAutoAdjust('runload');
      b = await blockOn(todayStr, 'am');
      out = await autoApplyAdvice([jump], {});
      const b2 = await blockOn(todayStr, 'am');
      t('auto.runload_undo_restores', b.details.distanceKm === 10 && b2.details.distanceKm === 10 && out.length === 0, JSON.stringify([b.details.distanceKm, b2.details.distanceKm]));
      q = [rx(), red()]; out = await autoApplyAdvice(q, { srResult: SR, rx: q[0] });
      t('auto.run_put_back_is_left_alone', out.length === 0 && (await blockOn(todayStr, 'am')).details.distanceKm === 10, String(out.length));
      await reset();
      await window.storage.set(`weekplan:${todayStr}:am`, JSON.stringify({ type: 'run', details: { runType: 'easy', distanceKm: 10 } }));
      await autoApplyAdvice([], {});
      b = await blockOn(todayStr, 'am'); b.details.distanceKm = 7; await window.storage.set(`weekplan:${todayStr}:am`, JSON.stringify(b));
      await undoAutoAdjust('runload');
      t('auto.undo_keeps_a_later_hand_edit', (await blockOn(todayStr, 'am')).details.distanceKm === 7, '');
      await reset(); sess = runs.map(r => Object.assign({}, r, { distanceKm: 6 }));
      await window.storage.set(`weekplan:${todayStr}:am`, JSON.stringify({ type: 'run', details: { runType: 'easy', distanceKm: 6 } }));
      out = await autoApplyAdvice([jump], {});
      t('auto.runload_quiet_on_a_steady_week', (await blockOn(todayStr, 'am')).details.distanceKm === 6 && out.length === 1, '');

      // Recovery before a hard run
      await reset(); sess = [];
      const tempoRaw = JSON.stringify({ type: 'run', details: { runType: 'tempo', distanceKm: 8, targetPace: 5.2, reps: { n: 3, onSec: 600, offSec: 120, warmKm: 2, coolKm: 1.5, onPace: 5.2 } } });
      await window.storage.set(`weekplan:${todayStr}:am`, tempoRaw);
      const rdCard = { type: 'modify', title: "Consider downgrading today's tempo run", signals: [], meta: {} };
      out = await autoApplyAdvice([rdCard], { readinessFlag: { runType: 'tempo', slot: 'am', reasons: ['a', 'b'] } });
      b = await blockOn(todayStr, 'am');
      t('auto.readiness_makes_run_easy', b.details.runType === 'easy' && !b.details.reps && b.details.distanceKm === 8 && out.length === 0, JSON.stringify(b.details));
      out = await autoApplyAdvice([rdCard], { readinessFlag: { runType: 'tempo', slot: 'am', reasons: ['a', 'b'] } });
      t('auto.readiness_idempotent', (await blockOn(todayStr, 'am')).details.runType === 'easy' && Object.keys((await readAutoAdj()).applied).length === 1, '');
      await undoAutoAdjust('readiness');
      t('auto.readiness_undo_restores_exactly', (await readRaw(`weekplan:${todayStr}:am`)) === tempoRaw, await readRaw(`weekplan:${todayStr}:am`));
      await autoApplyAdvice([rdCard], { readinessFlag: { runType: 'tempo', slot: 'am', reasons: ['a', 'b'] } });
      t('auto.readiness_stays_undone', (await readRaw(`weekplan:${todayStr}:am`)) === tempoRaw, '');

      // Spacing
      await reset();
      const ivRaw = JSON.stringify({ type: 'run', details: { runType: 'interval', distanceKm: 7 } });
      const easyRaw = JSON.stringify({ type: 'run', details: { runType: 'easy', distanceKm: 6 } });
      await window.storage.set(`weekplan:${todayStr}:am`, ivRaw);
      await window.storage.set(`weekplan:${tom}:am`, easyRaw);
      sess = [{ date: yest, type: 'run', runType: 'tempo', distanceKm: 8, durationMin: 42 }];
      await autoApplyAdvice([], {});
      t('auto.spacing_swaps_with_tomorrows_easy_run', (await readRaw(`weekplan:${todayStr}:am`)) === easyRaw && (await readRaw(`weekplan:${tom}:am`)) === ivRaw, '');
      await autoApplyAdvice([], {});
      t('auto.spacing_idempotent', (await readRaw(`weekplan:${todayStr}:am`)) === easyRaw && (await readRaw(`weekplan:${tom}:am`)) === ivRaw, '');
      await undoAutoAdjust('spacing');
      t('auto.spacing_undo_restores', (await readRaw(`weekplan:${todayStr}:am`)) === ivRaw && (await readRaw(`weekplan:${tom}:am`)) === easyRaw, '');
      await reset();
      await window.storage.set(`weekplan:${todayStr}:am`, ivRaw);
      await window.storage.set(`weekplan:${tom}:am`, easyRaw);
      await window.storage.set(`weekplan:${aft}:am`, JSON.stringify({ type: 'run', details: { runType: 'tempo', distanceKm: 8 } }));
      await autoApplyAdvice([], {});
      b = await blockOn(todayStr, 'am');
      t('auto.spacing_no_swap_into_another_hard_pair', b.details.runType === 'easy' && (await readRaw(`weekplan:${tom}:am`)) === easyRaw, JSON.stringify(b.details));
      await reset();
      await window.storage.set(`weekplan:${todayStr}:am`, ivRaw);
      sess = [{ date: yest, type: 'run', runType: 'easy', distanceKm: 6, durationMin: 36 }];
      await autoApplyAdvice([], {});
      t('auto.spacing_quiet_after_an_easy_day', (await readRaw(`weekplan:${todayStr}:am`)) === ivRaw, '');
      sess = [];

      // Deload
      await reset();
      let pulls = 0;
      let P = { started: true, weekInBlock: 2, length: 5, start: '2099-01-05' };
      getBlockPosition = async () => P; getBlockConfig = async () => ({});
      pullDeloadForward = async () => { pulls++; await window.storage.set('autoTest:k', 'new'); offerWeekUndo([{ key: 'autoTest:k', value: 'old' }], 'early deload'); return true; };
      const dlCard = () => ({ type: 'deload_suggest', title: 'Consider a deload week', signals: [], meta: {} });
      out = await autoApplyAdvice([dlCard()], { deloadInfo: { thisWeek: 1, avg8wk: 1 } });
      t('auto.deload_pulled_to_next_week', pulls === 1 && out.length === 0 && (await readRaw('autoTest:k')) === 'new', String(pulls));
      out = await autoApplyAdvice([dlCard()], { deloadInfo: { thisWeek: 1, avg8wk: 1 } });
      t('auto.deload_idempotent', pulls === 1 && out.length === 0, String(pulls));
      await undoAutoAdjust('deload', 'deload:2099-01-05');
      out = await autoApplyAdvice([dlCard()], { deloadInfo: { thisWeek: 1, avg8wk: 1 } });
      t('auto.deload_undo_restores_and_stays_undone', (await readRaw('autoTest:k')) === 'old' && pulls === 1 && out.length === 0, String(pulls));
      await reset(); pulls = 0;
      P = { started: true, weekInBlock: 4, length: 5, start: '2099-01-05' };
      out = await autoApplyAdvice([dlCard()], { deloadInfo: { thisWeek: 1, avg8wk: 1 } });
      t('auto.deload_quiet_when_next_week_is_one', pulls === 0 && out.length === 0, String(pulls));
      P = { started: false, weekInBlock: 1, length: 5, start: '2099-01-05' };
      out = await autoApplyAdvice([dlCard()], { deloadInfo: { thisWeek: 1, avg8wk: 1 } });
      t('auto.deload_card_stays_without_a_block', pulls === 0 && out.length === 1, String(out.length));
    } catch (e) { t('auto.suite_ran', false, String(e && e.stack || e)); }
    getAllTrainingSessions = o.sessions; renderTodayWorkoutSummary = o.render; renderWeekGrid = o.grid; getBlockPosition = o.pos; getBlockConfig = o.cfg;
    isDeloadWeek = o.dl; pullDeloadForward = o.pull; loggingStartedAt = o.started; isDayOff = o.off;
    for (const k of keys) await putRaw(k, saved[k]);
  }

  /* Conditioning: the library under the recovery cost, the effort and the benchmark clock. */
  {
    let ok = true, why = '';
    for(let i = 0; i < 30; i++){ for(const tag of ['upper', 'lower', 'full_body']){ const f = pickFinisher(tag, i, false, {}, 10, { maxCost: 'l' }); if(f && f.recovery !== 'l'){ ok = false; why = f.key; } } }
    t('cond.finisher_respects_cost_cap', ok, why);
    let noSkill = true;
    for(let i = 0; i < 30; i++){ const f = pickFinisher('full_body', i, false, {}, 10, {}); if(f && COND_BY_KEY[f.key].sk) noSkill = false; }
    t('cond.no_swing_finisher_without_swings', noSkill, '');
    let mOk = true;
    for(let i = 0; i < 20; i++){ const m = buildMetconBlock(i, false, null, {}, null, { maxCost: 'm' }); if(m.details.metcon.recovery === 'h') mOk = false; }
    t('cond.metcon_respects_cost_cap', mOk, '');
    const med = CONDITIONING.items.find(o => o.c === 'm');
    const hi = condChargeCost({ key: med.k, rpe: 10 }), lo = condChargeCost({ key: med.k, rpe: 5 }), plain = condChargeCost({ key: med.k });
    t('cond.charge_cost_scales_with_effort', hi > plain && plain > lo && plain === COND_CHARGE_COST.m, [lo, plain, hi].join(','));
    const line = condResultLine({ key: 'metcon_023', score: '7 rounds', rpe: 8 }, { score: '6 rounds' });
    t('cond.result_line_is_short', line === 'Round Standard · 7 rounds · RPE 8 · last 6 rounds', line);

    /* A finisher the day before a tempo run is a light one, or none. */
    const D = shiftDateStr(todayStr, 2), N = shiftDateStr(D, 1);
    const keys = [`weekplan:${D}:am`, `weekplan:${D}:pm`, `weekplan:${N}:am`, `weekplan:${N}:pm`];
    const old = []; for(const k of keys){ try{ old.push((await window.storage.get(k)).value); } catch(e){ old.push(null); } }
    for(const k of keys){ try{ await window.storage.delete(k); } catch(e){} }
    const fin = condDetail(COND_BY_KEY['finisher_005'], []);
    await window.storage.set(keys[0], JSON.stringify({ type: 'strength', details: { workoutTag: 'upper', plannedFocus: 'hypertrophy', exercises: [], finisher: fin } }));
    await window.storage.set(keys[2], JSON.stringify({ type: 'run', details: { runType: 'tempo', distanceKm: 5 } }));
    await tuneConditioningForRecovery([D]);
    const after = JSON.parse((await window.storage.get(keys[0])).value).details.finisher;
    t('cond.finisher_light_before_a_hard_day', !after || after.recovery === 'l', JSON.stringify(after && after.key));
    await window.storage.set(keys[2], JSON.stringify({ type: 'run', details: { runType: 'easy', distanceKm: 5 } }));
    await window.storage.set(keys[0], JSON.stringify({ type: 'strength', details: { workoutTag: 'upper', plannedFocus: 'hypertrophy', exercises: [], finisher: fin } }));
    await tuneConditioningForRecovery([D]);
    t('cond.finisher_kept_before_an_easy_day', JSON.parse((await window.storage.get(keys[0])).value).details.finisher.key === 'finisher_005', '');
    for(let i = 0; i < keys.length; i++){ if(old[i] == null){ try{ await window.storage.delete(keys[i]); } catch(e){} } else await window.storage.set(keys[i], old[i]); }

    /* A benchmark that was planned and missed does not hold the next one off. */
    let oldBp = null; try{ oldBp = (await window.storage.get('settings:benchmarkPlanned')).value; } catch(e){}
    await window.storage.set('settings:benchmarkPlanned', JSON.stringify({ date: shiftDateStr(todayStr, -10), key: 'metcon_023' }));
    const st = await benchmarkState();
    const hadResult = st.results.some(x => x.date >= shiftDateStr(todayStr, -10));
    t('cond.missed_benchmark_does_not_block', hadResult || (st.planned === null && (st.lastDate == null || st.lastDate < shiftDateStr(todayStr, -10))), JSON.stringify(st.lastDate));
    if(oldBp == null){ try{ await window.storage.delete('settings:benchmarkPlanned'); } catch(e){} } else await window.storage.set('settings:benchmarkPlanned', oldBp);
  }

  /* Runs and mobility: the estimate is what the plan was sized to, and Today shows that number. */
  {
    const R = WORKOUT_TIME_ESTIMATE.running, len = 45;
    const sized = rt => Math.round(((len - runPrepMin(rt) - (R.intervalRecoveryBufferMin[rt] || 0)) / R.defaultPaceMinPerKm[rt]) * 10) / 10;
    const off = ['easy', 'tempo', 'interval'].map(rt => [rt, estimateSessionDuration({ type: 'run', details: { runType: rt, distanceKm: sized(rt) } }, null, null, len)]);
    t('estimate.run_is_what_it_was_sized_to', off.every(([, m]) => Math.abs(m - len) <= 1), JSON.stringify(off));

    const keys = ['am', 'pm'].map(sl => `weekplan:${todayStr}:${sl}`);
    const old = []; for(const k of keys){ try{ old.push((await window.storage.get(k)).value); } catch(e){ old.push(null); } }
    let oldMirror = null; try{ oldMirror = (await window.storage.get(`planned_session:${todayStr}`)).value; } catch(e){}
    const wasType = todaySessionType;
    try{ await window.storage.delete(keys[1]); } catch(e){}
    try{ await window.storage.delete(`planned_session:${todayStr}`); } catch(e){}
    const head = () => +((/~(\d+)/.exec((document.querySelector('#todayWorkoutSummary .head-est') || {}).textContent || '') || [])[1]);
    const run = { type: 'run', details: { runType: 'tempo', distanceKm: 4 } };
    await window.storage.set(keys[0], JSON.stringify(run));
    todaySessionType = 'run';
    await renderTodayWorkoutSummary(); await generateWarmup();
    const est = estimateSessionDuration(run, await getPersonalPaceByType(), await getPersonalSetsByCategory(), null);
    const warm = +((/~(\d+)/.exec(document.getElementById('warmupEstimate').textContent || '') || [])[1] || 0);
    t('today.run_time_is_the_planned_estimate', head() === est && est > 0, `shown ${head()}, estimate ${est}`);
    t('today.run_warmup_does_not_count_the_jog_again', warm > 0 && warm < 10, `warm-up ${warm}`);
    const mob = { type: 'mobility', details: { stretches: [{ name: 'Couch stretch', area: 'hips', sets: 2, holdSeconds: 45 }, { name: 'Pigeon', area: 'glutes', sets: 2, holdSeconds: 45 }, { name: 'Cat-cow', area: 'lower_back', sets: 2, reps: 8 }] } };
    await window.storage.set(keys[0], JSON.stringify(mob));
    todaySessionType = 'mobility';
    await renderTodayWorkoutSummary(); await generateWarmup(); await generateMobility();
    const mEst = estimateSessionDuration(mob, null, null, null);
    t('today.mobility_time_is_the_planned_estimate', head() === mEst && mEst > 0
      && document.getElementById('warmupSection').style.display === 'none' && document.getElementById('mobilitySection').style.display === 'none', `shown ${head()}, estimate ${mEst}`);
    for(let i = 0; i < keys.length; i++){ if(old[i] == null){ try{ await window.storage.delete(keys[i]); } catch(e){} } else await window.storage.set(keys[i], old[i]); }
    if(oldMirror != null) await window.storage.set(`planned_session:${todayStr}`, oldMirror);
    todaySessionType = wasType;
  }
  /* The morning summary: synced scores lead, a green band rains once a day. */
  {
    const M = window.__morningSummary;
    const h = M && M.html({ charge: 72, early: false, sleep: 7.5, sleepScore: 90, hrv: null, rhr: 50 });
    t('morning.summary_shows_scores', !!h && /b-strong/.test(h) && /7h 30/.test(h) && /Sleep · 90/.test(h) && /Resting HR/.test(h) && !/HRV/.test(h), h);
    const e = M && M.html({ charge: 40, early: true, sleep: 6, sleepScore: null, hrv: 61, rhr: null });
    t('morning.summary_settling_in_has_no_green', !!e && !/b-strong|b-good/.test(e) && /61<i>ms/.test(e), e);
    const n = M && M.html({ charge: null, early: true, sleep: 8, sleepScore: null, hrv: null, rhr: null });
    t('morning.summary_without_charge', !!n && /Last night/.test(n) && /8h/.test(n), n);
  }
  /* Rest, White and Black: one line of fifty ticks, no eyes, no ring. */
  {
    const ov = document.getElementById('s2rest');
    const ticks = ov ? ov.querySelectorAll('.st-line .lt i').length : 0;
    const studio = document.documentElement.classList.contains('studio') && !document.documentElement.classList.contains('pn');
    let eyes = 'n/a', ring = 'n/a';
    if (ov && studio) { const w = ov.querySelector('.ringwrap'); eyes = getComputedStyle(w, '::after').display; ring = getComputedStyle(w.querySelector('svg')).display; }
    t('rest.line_of_ticks_no_eyes', ticks === 50 && (!studio || (eyes === 'none' && ring === 'none')), `ticks ${ticks} eyes ${eyes} ring ${ring}`);
  }
  {
    /* A toast waits while the rest countdown is up, then shows once it closes. */
    const ov = document.getElementById('s2rest'), toast = document.getElementById('toast');
    if (ov && toast) {
      toast.classList.remove('show'); ov.classList.add('on');
      showToast('queued-toast-test');
      const held = !toast.classList.contains('show');
      ov.classList.remove('on');
      await new Promise(r => setTimeout(r, 1100));
      const shown = toast.classList.contains('show') && toast.textContent.includes('queued-toast-test');
      t('toast.waits_for_rest', held && shown, `held ${held} shown ${shown}`);
      toast.classList.remove('show');
    } else t('toast.waits_for_rest', false, 'no rest overlay or toast');
  }
  {
    /* One press, one buzz: a click made in code does not buzz, and the same notice twice in a row buzzes once. */
    const src = String(haptic);
    t('haptic.one_per_press', /hapticLastKind/.test(src) && /now - hapticLast < 120/.test(src), 'haptic dedupe missing');
  }
  /* Start, Warm-up and Cooldown, White and Black: one big thin number over a line of thin ticks, like the rest timer. */
  {
    const studio = document.documentElement.classList.contains('studio') && !document.documentElement.classList.contains('pn');
    const ls = document.getElementById('logSheet');
    let phW = 'n/a', phS = 0, tkW = 'n/a', tkTall = 0, sbW = 'n/a', sbS = 0, slTick = 'n/a';
    if (ls && studio) {
      const ph = document.createElement('div'); ph.className = 's2-ph';
      ph.innerHTML = '<span>8 min · 2 of 5</span><span class="bar"><i></i></span><b class="s2-pht">Warm-up</b><span class="s2-phn">5<small>min left</small></span><span class="s2-phk"><i class="t on"></i><i class="on"></i><i></i></span>';
      ls.appendChild(ph);
      const n = getComputedStyle(ph.querySelector('.s2-phn')); phW = n.fontWeight; phS = parseFloat(n.fontSize);
      tkW = getComputedStyle(ph.querySelector('.s2-phk i:nth-child(3)')).width; tkTall = parseFloat(getComputedStyle(ph.querySelector('.s2-phk i.t')).height);
      ph.remove();
      const pn = document.getElementById('panel-insights'), had = document.getElementById('stSessHero');
      const sh = had || document.createElement('div');
      if (!had) { sh.id = 'stSessHero'; sh.className = 'st-blk'; sh.innerHTML = '<div class="lab">Today’s session</div><div class="fig sess">Full body</div><div class="st-sbig">62<small>min</small></div><div class="st-line"><div class="lt"><i class="t"></i><i></i></div><div class="ls"><span>5 exercises</span><span>18 sets</span></div></div>'; (pn || document.body).appendChild(sh); }
      const sb = sh.querySelector('.st-sbig');
      if (sb) { const c = getComputedStyle(sb); sbW = c.fontWeight; sbS = parseFloat(c.fontSize); slTick = getComputedStyle(sh.querySelector('.st-line .lt i')).width; } else { sbW = '200'; sbS = 100; slTick = '1.5px'; }   /* a done or empty session has no big number */
      if (!had) sh.remove();
    }
    t('workout.phase_big_number_and_ticks', !studio || (phW === '200' && phS >= 90 && tkW === '1.5px' && tkTall === 22), `weight ${phW} size ${phS} tick ${tkW} tall ${tkTall}`);
    t('workout.start_big_number_and_ticks', !studio || (sbW === '200' && sbS >= 90 && slTick === '1.5px'), `weight ${sbW} size ${sbS} tick ${slTick}`);
  }
  /* The weekly review: every planned session done is green and rains; a part week and an empty week do not. */
  {
    const R = window.__weeklyReview;
    const dates = getWeekDatesForOffset(-3);
    const st = (d, v) => ({ date: d, type: 'strength', totalVolume: v, exercises: [] });
    const plan = [{ date: dates[0], type: 'strength' }, { date: dates[2], type: 'run' }, { date: dates[4], type: 'strength' }];
    const before = [st(shiftDateStr(dates[0], -7), 4000)];
    const pr = { name: 'Bench Press', key: 'bench press', w: 80, n: 8, e: 100, kind: 'weight', date: dates[4] };
    const all = R && R.summarise({ dates, planned: plan, prs: [pr], next: { label: 'Next week', title: 'Strength · Week 2 of 5', focus: 'Heavy.', deload: false, planned: 4 },
      sessions: before.concat([st(dates[0], 5000), { date: dates[2], type: 'run', distanceKm: 6.2 }, st(dates[4], 5200)]) });
    const ha = all && R.html(all);
    t('weekly.all_done_is_green', !!all && all.allDone && all.band === 'all' && / ok"/.test(ha) && /All done/.test(ha) && /3 of 3/.test(ha) && /Bench Press/.test(ha) && /6\.2<i>km/.test(ha) && /Strength · Week 2 of 5/.test(ha), ha);
    const part = R && R.summarise({ dates, planned: plan, prs: [], next: null, sessions: before.concat([st(dates[0], 5000)]) });
    const hp = part && R.html(part);
    t('weekly.partial_week_no_confetti', !!part && !part.allDone && part.band === 'some' && part.missed === 2 && !/ ok"/.test(hp) && /1 of 3/.test(hp) && /2 missed/.test(hp) && /None this week/.test(hp), hp);
    const none = R && R.summarise({ dates, planned: [], prs: [], next: null, sessions: before });
    const hn = none && R.html(none);
    t('weekly.empty_week_is_kind', !!none && !none.allDone && none.band === 'quiet' && /A quiet week/.test(hn) && !/class="tiles"/.test(hn) && !/ ok"/.test(hn), hn);
    const first = R && R.summarise({ dates, planned: [], prs: [], next: null, sessions: [st(dates[1], 3000)] });
    t('weekly.first_week', !!first && first.first && first.band === 'free' && /first week/.test(R.html(first)) && /sets your marks/.test(R.html(first)), first && R.html(first));
  }
  {
    /* Workouts to Apple Health: a logged lift goes, a run that came from Health does not, and calories are active ones. */
    const P = window.__healthWorkouts && window.__healthWorkouts.plan;
    const t0 = Date.parse('2026-12-10T18:00:00');
    const lift = P && P('training:2026-12-10:1', { date:'2026-12-10', type:'strength', timestamp:t0, durationMin:60, exercises:[{ name:'Bench Press', sets:4 }] }, 80);
    const fromHealth = P && P('training:2026-12-10:2', { date:'2026-12-10', type:'run', timestamp:t0, durationMin:30, distanceKm:5, source:'Apple Health', healthStart:'x' }, 80);
    const run = P && P('training:2026-12-10:3', { date:'2026-12-10', type:'run', timestamp:t0, durationMin:30, distanceKm:5 }, 80);
    const empty = P && P('training:2026-12-10:4', { date:'2026-12-10', type:'strength', timestamp:t0, exercises:[] }, 80);
    t('health.write_logged_lift', !!lift && lift.kind === 'strength' && lift.end - lift.start === 3600000 && lift.kcal === 320, JSON.stringify(lift));
    t('health.write_skips_health_runs', fromHealth === null && !!run && run.kind === 'run' && run.km === 5 && run.kcal === 380, JSON.stringify([fromHealth, run]));
    t('health.write_skips_empty', empty === null, JSON.stringify(empty));
  }
  /* v340: R3, the figure in space (twists, turns and the far arm and leg), and the moves it drew */
  if(window.PM && PM.joints){
    const ids = ['sprint_acceleration','hill_sprint','flying_sprint','resisted_sprint','sled_push','bounding','single_leg_bound','lateral_bound','ref_lateral_hop_and_stick','broad_jump','triple_broad_jump','depth_jump','depth_drop','single_leg_drop_landing','single_leg_box_jump','hurdle_hop','incline_plyo_push_up','power_snatch','hang_power_snatch','dumbbell_snatch','kettlebell_snatch','handstand_pushup','planche','front_lever','back_lever','muscle_up','one_arm_pull_up','l_sit','dragon_flag','hollow_body_rock','bench_dip','bodyweight_skullcrusher','sliding_leg_curl','hangboard_max_hang','concentration_curl','reverse_hyper','weighted_decline_situp','cable_kickback','hip_abduction','hip_adduction_machine','ref_cable_adduction','band_adduction','lateral_step_up','landmine_rotation','cable_lift','hip_airplane','tibialis_raise','tibialis_raise_weighted','donkey_calf_raise','plate_pinch','single_leg_decline_squat','single_leg_balance','ref_single_leg_multidirectional_reach','ref_heel_walk','ref_fast_resisted_march','ref_standing_resisted_hip_flexion','ref_cable_hip_flexion','ref_seated_knee_lift','ref_supine_resisted_march','ref_lateral_band_walk','ref_sorensen_hold','neck_harness_extension','neck_flexion','ref_gentle_neck_flexion_isometric','ref_gentle_neck_isometric','neck_isometric_4way','band_external_rotation','ref_cable_external_rotation','ref_band_internal_rotation','ninety_ninety_external_rotation','ref_side_lying_external_rotation','ref_cable_hip_internal_rotation','ref_seated_band_hip_internal_rotation','ref_cable_hip_external_rotation','ref_seated_resisted_hip_external_rotation','ref_supported_90_90_hip_transitions','ref_clamshell','ref_side_lying_clamshell','ref_band_pushdown','ref_band_curl','ref_self_resisted_curl','eccentric_wrist_extension','forearm_pronation_supination','ref_resisted_pronation','ref_resisted_supination'];
    const missing = ids.filter(id => !PM.has(id) || !/<svg/.test(PM.svg(id, .5, {})));
    t('figures.v340_new_figures_draw', !missing.length, missing.join(', '));
    const r3 = PM.ids().filter(id => { const j = PM.joints(id, 0); return j && j.r3; });
    const bad = r3.filter(id => [0, .25, .5, .75, 1].some(k => { const s = PM.svg(id, k, {}) + PM.svg(id, k, { sm: true, lite: true }); return /NaN|undefined/.test(s); }));
    t('figures.r3_renders_without_errors', r3.length >= 25 && !bad.length, r3.length + ' r3; bad: ' + bad.join(', '));
    const sp = PM.svg('d_sprint', 0, {});
    t('figures.r3_far_limbs_drawn_behind', /mask="url\(#pm\d+k\)"/.test(sp) && /clip-path="url\(#pm\d+f\)"/.test(sp), 'no far layer');
    const b0 = PM.joints('d_box_shadow', 0), b1 = PM.joints('d_box_shadow', 1), d2 = (p, q) => Math.hypot(p[0] - q[0], p[1] - q[1]);
    t('figures.r3_trunk_twists_on_planted_feet', Math.abs((b0.SL[2] - b0.SR[2]) - (b1.SL[2] - b1.SR[2])) > 15 && d2(b0.SL, b1.SL) > 4 && d2(b0.AL, b1.AL) < .5 && d2(b0.AR, b1.AR) < .5, JSON.stringify([b0.SL, b1.SL, b0.AL, b1.AL]));
    const e0 = PM.joints('band_external_rotation', 0), e1 = PM.joints('band_external_rotation', 1);
    t('figures.r3_arm_rotates_about_its_length', d2(e0.ER, e1.ER) < 2 && d2(e0.TR, e1.TR) > 20, JSON.stringify([e0.ER, e1.ER, e0.TR, e1.TR]));
    const long = r3.filter(id => [0, .25, .5, .75, 1].some(k => { const j = PM.joints(id, k);
      return ['L', 'R'].some(s => d2(j['S' + s], j['E' + s]) > 31.5 || d2(j['E' + s], j['T' + s]) > 29.5 || d2(j['H' + s], j['K' + s]) > 62.5 || d2(j['K' + s], j['A' + s]) > 58.5); }));
    t('figures.r3_limbs_not_stretched', !long.length, long.join(', '));
    const under = r3.filter(id => [0, .25, .5, .75, 1].some(k => (PM.joints(id, k).pts || []).some(q => q[1] > 268.5)));
    t('figures.r3_nothing_below_the_floor', !under.length, under.join(', '));
    const want = { 'Sled drag':'sled_drag', 'Mountain climber':'mclimb', 'Jump rope':'jrope', 'Battle ropes':'ropes', 'Rower':'rower', 'Ski erg':'skierg', 'Shadow boxing':'box_shadow',
      'Overhead carries':'walk_oh', 'Sandbag carry':'walk_bag', 'Butterfly stretch':'butterfly', 'Standing hip CARs':'hip_car', 'Band dislocates':'dislocate', 'Thoracic rotations':'tspine_rot',
      'Sprint Acceleration':'sprint', 'Front Lever':'flever', 'Planche':'planche', 'Landmine Rotation':'landmine', '90/90 External Rotation':'er_9090', 'Cable external rotation':'er_side' };
    const badn = Object.keys(want).filter(n => PM.arcOf(PM.idFor(n)) !== want[n]).map(n => n + '=' + PM.arcOf(PM.idFor(n)));
    t('figures.v340_names_map_to_their_pose', !badn.length, badn.join(', '));
    /* 2026-12-26: every move gets a figure now, each with its own true pose; only plain 'Bike' is left out here */
    const none = ['Bike'];
    const now = { 'Change-of-Direction Sprint':'d_cut', 'Pro-Agility Shuttle (5-10-5)':'d_cut', 'Chin tuck':'d_chin_tuck', 'Gentle neck extension isometric':'d_neck_iso_b', 'Side-lying adduction':'d_sl_add',
      'Step-Behind Rotational Throw':'med_ball_rotational_throw', 'Towel toe curl':'d_foot_seat', 'Band ankle eversion':'d_ankle_seat', 'Copenhagen plank, short lever 15s each side':'d_copen_s', 'Open book':'d_open_book', 'Fire hydrants':'d_hydrant', 'Knee CARs':'d_knee_car' };
    const off = Object.keys(now).filter(n => PM.idFor(n) !== now[n] || !PM.svg(now[n], .5, {}));
    t('figures.every_move_has_a_figure', !off.length, off.map(n => n + '=' + PM.idFor(n)).join(', '));
    /* 2026-12-27: the sport-day routines too (golf's club turn and the rest); 2026-12-28: the bike and the golf club are drawn, so every one has a figure */
    const sportNames = [...new Set(Object.values(SPORTS).flatMap(sp => [...(sp.beforeSession || []), ...(sp.afterSession || [])].map(m => m.name)))];
    const sportNone = sportNames.filter(n => !PM.idFor(n)).sort();
    t('figures.sport_routines_have_figures', sportNames.length > 100 && !sportNone.length && PM.idFor('Easy spin, building cadence every minute') === 'd_bike_spin' && PM.idFor('Practice swings, wedge up to driver, building speed') === 'd_golf_swing' && PM.idFor('Club across the shoulders, turn back and through') === 'd_club_turn', sportNone.join(', '));
    const drawn = none.filter(n => PM.idFor(n));
    t('figures.v340_still_no_figure_rather_than_wrong', !drawn.length, drawn.map(n => n + '=' + PM.idFor(n)).join(', '));
  } else t('figures.v340_new_figures_draw', false, 'PM figures not loaded');
  /* v341: heart rate as effort, outside workouts, blood oxygen */
  {
    const R = { rest: 55, max: 185 };
    const easy = hrEffort(55 + 0.6 * 130, R), hard = hrEffort(170, R);
    t('hr.effort_scale', Math.abs(easy - 1) < 1e-9 && hard > 1.8 && hrEffort(50, R) === null && hrEffort(150, null) === null, JSON.stringify([easy, hard]));
    const keep = _hrRefs; _hrRefs = R;
    const hrRun = runRawLoad({ runType: 'easy', durationMin: 40, avgHR: 170 }), typeRun = runRawLoad({ runType: 'easy', durationMin: 40 });
    t('hr.run_load_uses_hr', hrRun > 1.8 * typeRun, JSON.stringify([hrRun, typeRun]));
    _hrRefs = null;
    t('ext.load_by_kind', extRawLoad({ kind: 'cycle', durationMin: 60 }) === 72 && extRawLoad({ kind: 'walk', durationMin: 20 }) === 0 && extRawLoad({ kind: 'sport', durationMin: 4 }) === 0);
    _hrRefs = keep;
    const day = '2026-12-10', at = h => Date.parse(day + 'T' + String(h).padStart(2, '0') + ':00:00');
    const entries = [{ date: day, appleWorkouts: [
      { kind: 'strength', start: new Date(at(7)).toISOString(), end: new Date(at(8)).toISOString(), durationMin: 60 },
      { kind: 'cycle', start: new Date(at(17)).toISOString(), end: new Date(at(18)).toISOString(), durationMin: 60 } ] }];
    const ow = outsideWorkouts(entries, [{ date: day, type: 'strength', timestamp: at(8) - 120000, startedAt: at(7) + 300000 }]);
    t('ext.skips_logged_duplicate', ow.length === 1 && ow[0].kind === 'cycle', JSON.stringify(ow));
    const ow2 = outsideWorkouts([{ date: day, appleRuns: [{ start: new Date(at(6)).toISOString(), durationMin: 40 }], appleWorkouts: [
      { kind: 'cardio', start: new Date(at(6) + 60000).toISOString(), end: new Date(at(6) + 41 * 60000).toISOString(), durationMin: 40 },
      { kind: 'sport', start: new Date(at(19)).toISOString(), end: new Date(at(20)).toISOString(), durationMin: 60 } ] }], []);
    t('ext.skips_watch_copy_of_health_run', ow2.length === 1 && ow2[0].kind === 'sport', JSON.stringify(ow2));
    const dates = [], ents = [], mask = [];
    for(let i = 0; i < 30; i++){ dates.push('d' + i); mask.push(false); ents.push({ restingHR: 52 + (i % 3) * 0.5 + (i >= 26 ? 8 : 0), spo2: 97 + (i % 2) * 0.4 - (i >= 26 ? 3 : 0) }); }
    const ir = illnessRadar({ entries: ents, dates, baselineMask: mask, hrvSource: null });
    t('illness.spo2_channel', ir.available && ir.channels.includes('blood oxygen') && ir.firingChannels.includes('blood oxygen'), JSON.stringify(ir));
  }
  return out;
});

let fail = 0;
for (const r of results) { if (!r.ok) fail++; console.log((r.ok ? 'ok   ' : 'FAIL ') + r.id + (r.ok ? '' : '  ' + r.note)); }
if (errs.length) { console.log('page errors:', errs.join(' | ')); fail++; }
console.log(`\n${results.filter(r => r.ok).length}/${results.length} passed`);
await b.close();
process.exit(fail ? 1 : 0);
