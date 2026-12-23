# Uptempo (repo: DOGFOOD)

An iPhone training app, shipped through TestFlight. The Swift app in `native/` is the product. The old web
app, `index.html`, is the reference its answers and screens are checked against.

Older names (Dogfood, Pacemade) live on in the repo, the targets, the storage keys and the app id
`com.touringgroup.dogfood`. Leave them: phones, App Store Connect and the build depend on them.

**How to work:** finish what the owner asked for without checking in on small things. Before long work, say the
plan in a sentence. The rules under "Ask first" still hold.

## Where to look

| Need | File |
|---|---|
| Decisions, what is open, what must happen before a release, the last few days | `docs/swift/PLAN.md`: read it before Swift work, and add a line or two when you finish something |
| Why something older is the way it is | `docs/swift/LOG.md`: search it, don't read it through |
| Which word to use on screen | `docs/swift/WORDS.md`; for tone, `VOICE.md` |
| Stored data, and what was left out of Swift on purpose | `docs/swift/STORAGE.md`, `DATA.md`, `CUTS.md` |
| Signing, TestFlight set-up, the widget's App Group | `IOS.md` |
| Prices, legal and store tasks | `docs/LAUNCH.md` |

## Build and test

- Swift compiles and tests on GitHub's Macs (`native.yml`), on every push that touches `native/` or `spec/`. Put
  `[shots]` in the commit message for screenshots, `[tabs]` or `[taps]` for those checks. Then
  `tools/screens-from-log.py` pulls the pictures out of the job log.
- Macs are scarce and only the newest waiting run is kept, so push in batches. A job that failed with no steps
  never got a Mac: rerun it.
- Engine tests, where Swift is installed: `cd native/Engine && swift test`.
- Web reference: `node tools/build-web.mjs`, serve `www/` on port 8899, then `node tools/engine-tests.mjs`.
- Generated, so change the source and rebuild: `spec/` (`tools/spec-dump.mjs`), `Resources/foods.json`
  (`tools/food-build.mjs --write`), `Resources/exercises.json` (`tools/exercises-build.mjs`), the Xcode project
  (`native/project.yml`).

## Ask first

- **Never ship** (push to `main`, run `testflight.yml`, or upload anything) unless the owner says ship, push or
  TestFlight in this chat, and ship only what they named. Building on a branch to check that it compiles is fine.
- Work on the branch the session gives you. No pull requests unless asked.

## Always

- Tests use made-up data only. The owner's real data lives on their phone.
- The repo and its build logs are public: no keys, contact details or personal data in either.
- Keep `NSHealthUpdateUsageDescription` in Info.plist and `native/project.yml`. The app writes to Apple Health.
- The privacy policy is in two places with the same words: `docs/privacy.html` and `SettingsModel.swift`.
- No model names in commits, code or docs.
- The owner reads on a phone: screenshots as PNG files, short text, and any approval question in its own last
  paragraph.

## Look

- "Studio": White and Studio Black themes, Inter at thin weights, a colour band per tab, black pill buttons, 22px
  side gutter, short labels.
- The mark is the owner's contour lines, cream #F3F0E8 on ink #0A0A0A, drawn once in
  `tools/art/uptempo-contours.json`; the scripts in `tools/` make every copy. Volt #D8FA36 is for the widget only.
- The wordmark is UPTEMPO, cream on dark, on the launch screen only.
