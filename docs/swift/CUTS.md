# Cut list (step 0)

Things in the current app not to port to Swift.

**Approved by the owner 2026-12-17: cut 1–20, keep 21–24.** The current app gets bug fixes only, so nothing is removed from it;
these are simply not built in Swift.
Checked against index.html at v.341 (2026-12-17), by grep and by running the app in White and Black.

## Cut (approved)

1. **Banner setting** (Settings › Display) — no visible effect in White or Black; 3 of 4 options look the same, the 4th recolours a hidden button only.
2. **The mark: piñata mascot and its eye animations** — lives in the old header, which Studio hides; not seen on any screen. ~80 functions, ~3,000 lines.
3. **Dev mode and "The mark" switch list** — 7 taps on the version number; only drives the hidden mark's 43 animation switches.
4. **Check for update, and the update banner** — web only. In the iPhone app it reads its own bundled copy, so it always says "Up to date".
5. **Health Shortcut relay** (Health Auto Export, install key, Cloudflare worker) — browser only; the iPhone app reads Apple Health directly.
6. **HRV** — switched off in code (`HRV_ENABLED = false`); the check-in field is hidden. The Oura-vs-Garmin HRV check goes with it.
7. **Old watch and ring number boxes** (sleep score, readiness, Body Battery, load ratio) — retired and hidden; kept only so old days load.
8. **Training load chart** (Train › Week) — "hidden by request" since Oct; still runs to feed one badge.
9. **Recommendation history and acceptance rates** — hidden by request; the app still saves every accept/dismiss and never shows it.
10. **Old Sunday review panel and "Share the shape"** — hidden in Studio; replaced by the new Week in review page.
11. **"Why this week" plan note** — hidden in Studio; Generate still writes it on every run.
12. **Plan check** (Build › Program › More) — a debug printout in a monospace box, not a feature.
13. **Export calendar** (Build › Program › More) — uses a browser download, which the iPhone app doesn't support; likely does nothing.
14. **Bedtime reminder** — can be turned on from the sleep note but there is no way to turn it off. Rebuild properly or drop.
15. **Paste-in import box and export text box** (Backup) — the file backup (share and pick a file) does the same job.
16. **Web install bits** — home-screen manifest, service worker, launch splash, "Add to Home Screen" support. Not needed in a native app.
17. **Own text size, high contrast and calm mode** — iOS already has these (Larger Text, Increase Contrast, Reduce Motion); use the system ones.
18. **"Subscriptions" in the Terms** — the app sells nothing; the clause describes something that doesn't exist.
19. **In-app changelog** (Settings › Version) — 832 entries for the web app; the Swift app starts its own short one.
20. **Reading old save formats** (stretches without a category, blocks without a stored plan, runs without a slot, etc.) — only port the ones a real phone export still contains; check in step 2.

## Keep (owner's answer: port these)

21. **Personal sync** (coach plan in, summary out) — turned on by 5 taps on the Backup heading. Used for coach plan changes? If yes keep; if no, cut.
22. **Personal sync through a Files folder** — the cloud sign-in does the same job; keep one way, not two.
23. **"Why the score moved" and "What the score is made of"** (Settings › About) — readouts for checking the engine, not for training. Built in Swift (AppCore `ScoreReadouts`).
24. **Rebalance week and Top up arms & shoulders** (Build › Program › More) — overlap with Generate plus priority muscles. Built in Swift (Engine `PlanTopUp`, AppCore `ProgramMore`).

## Looked at, keep

- **Test scenarios, engine suite, interface sweep** — no UI any more (console only), but `tools/spec-dump.mjs` uses them to make `spec/`.
- **Account & backup (cloud sign-in)** — visible in Settings, built 15 Dec, stops data being lost with a phone.
- **Widget and Live Activity** — native plugins, wired in; easier in Swift.
- **Streak** (Recover) — taken out in Sept, then brought back as its own sub-tab in Studio; it's the current design.
- **Mind** (Recover) — meditation minutes, own sub-tab, reads Apple Health.
- **Contour lines** — works (on, subtle, off); part of the Studio look.
- **Tab colour** (Black only) — works; part of the Studio look.
- **Daily practice, Mobility test, Strength and Mobility skills** — reachable from Build › Body, each saves its own data.
- **Morning tags** (stress, travel, late caffeine) and **drinks / unwell** — feed the score and the illness check.
- **Report a problem / Copy diagnostics** — small, useful for two testers.
- **Unavailable dates, 1/4/8-week Generate** — wired into plan generation.

## Dead code, not features (remove when porting, no decision needed)

- The whole pre-Studio look: old header, ground and masthead themes, Piñata look leftovers, old Today layout hidden under the Studio one.
- `.pn` switch: 891 CSS rules say "not .pn", but nothing ever sets `.pn`.
- Code that fills hidden sections (training load, rec history, Sunday panel) and then skips it via `sectionHiddenByMarkup`.
- The mood eyes on caps (stblink, stbob, stpop, stsleep): the Studio CSS retires them on every cap ("The band pill takes the eyes' place").

## Trimmed from the Swift app (approved by the owner 2026-12-19)

Gone from the screens only: records already saved (`mind:<date>`, `sync:*`, Health's `mindfulMin`
on a day) stay in storage, export and restore untouched.

1. **Mind** (Recover) — the chip, the Meditate timer sheet and its resume, the bell notification,
   the mind streak, Log minutes, the `mind` screen, and Apple Health's mindful minutes (no longer
   asked for or read). What would help suggests slow breathing in words, with no button.
2. **Streak** (Recover) — the chip and the sleep streak. The training streak moved to Train's Week
   ("3-week streak · 1 of 2 sessions this week", paused weeks said). Recover is Charge and Sleep.
3. **Personal sync** (5 taps on Backup & data: Sync, Paste a plan, a Files folder) — the account's
   backup does the job. The account's sign-in (Keychain `cloud-session`) is shared with account
   backup and is kept; personal sync's own device state is cleared once.
   **Came back 2026-12-20 (the owner's request), through the account only:** Settings › Coach makes
   and revokes coach keys, sends the summary to the coach and takes its plans and change proposals
   (Accept only writes). The 5-tap switch, Paste a plan and the Files folder stay cut. Its device
   state (`pm.sync.state`) is no longer cleared by the one-time cleanup (`pm.cutTrim1`).
4. **"Why the score moved" and "What the score is made of"** (About) — with the score sample log
   behind them. Report a problem stays.
5. **Placeholder pages** in Settings ("not in the Swift app yet") — never shown; the real pages are.
6. **Smart rest** moved from Settings › Notifications into the rest timer (same `settings:smartRest`).
