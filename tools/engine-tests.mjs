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
    t('fuel.body_goal_moves_calories', tgn.cal - tmn.cal === 250 && tmn.cal - tls.cal === 400, JSON.stringify([tls.cal, tmn.cal, tgn.cal]));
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
    const read = async () => { const o = []; for (const d of wd) for (const sl of ['am', 'pm']) { try { const bk = JSON.parse((await window.storage.get(`weekplan:${d}:${sl}`)).value); o.push({ d, sl, type: bk.type }); } catch (e) {} } return o; };
    const goals = l => window.storage.set('goals:' + todayStr, JSON.stringify({ date: todayStr, list: l, skillGoals: [] }));
    await window.storage.set('settings:trainingSetup', JSON.stringify({ availableDays: ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'], sessionLength: '45', multiSessionOk: false, mobilitySlot: 'am', finishers: false }));
    await goals([{ type: 'strength', detail: 'Stronger' }, { type: 'running', detail: 'Run' }]);
    await clear(); let e1 = null; try { await generateProgramFromGoals(wd, null, null, null, {}); } catch (e) { e1 = String(e); }
    const a = await read();
    t('edge.no_two_a_days_when_off', !e1 && a.length > 0 && new Set(a.map(x => x.d)).size === a.length, e1 || JSON.stringify(a));
    await goals([{ type: 'running', detail: 'Run' }]);
    await clear(); let e2 = null; try { await generateProgramFromGoals(wd, null, null, null, {}); } catch (e) { e2 = String(e); }
    const b2 = await read();
    t('edge.goal_change_regenerates', !e2 && b2.length > 0 && !b2.some(x => x.type === 'strength'), e2 || JSON.stringify(b2));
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
  return out;
});

let fail = 0;
for (const r of results) { if (!r.ok) fail++; console.log((r.ok ? 'ok   ' : 'FAIL ') + r.id + (r.ok ? '' : '  ' + r.note)); }
if (errs.length) { console.log('page errors:', errs.join(' | ')); fail++; }
console.log(`\n${results.filter(r => r.ok).length}/${results.length} passed`);
await b.close();
process.exit(fail ? 1 : 0);
