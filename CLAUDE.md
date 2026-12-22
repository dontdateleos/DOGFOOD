# Uptempo (repo: DOGFOOD; was Pacemade)

A training app for two testers (the owner and their partner) on iPhones, shipped through TestFlight.
App id `com.touringgroup.dogfood` stays as it is.

**Now in progress: the move to Swift.** Read `docs/swift/PLAN.md` first and update its Progress log before
the chat ends.

## The web source

- The old web app in its Capacitor shell is retired: nothing builds or ships it. `index.html` (~61k lines)
  stays as the source the Swift app's answer files are made from. Its icon and launch art live on in
  `ios/App/App/Assets.xcassets`, which the Swift project uses.
- Build the bundle: `node tools/build-web.mjs`, serve `www/` on port 8899
  (`cd www && python3 -m http.server 8899`), then `node tools/engine-tests.mjs` (all must pass).
- Swift CI (`.github/workflows/native.yml`): engine and release run on every push to native/ or spec/; the
  screenshot job runs only when the pushed commit's message contains `[shots]`. Runs queue, they don't
  cancel each other: when several workers share a branch, merge before pushing and push in batches.
- `spec/` is generated from the running app by `node tools/spec-dump.mjs`. Never edit it by hand.
- Version: `APP_VERSION` and the changelog map near it in index.html (`2026.11.30.NNN`), bumped once per
  TestFlight release.

## Standing rules

- **Never ship** (push to `main`, run `testflight.yml`, or upload anything) unless the owner says ship,
  push or TestFlight in this chat, and ship only what they named. Building with `native.yml` on a branch
  to check that it compiles is fine.
- Work on the branch the session gives you. No pull requests unless asked.
- No model names in commits, code or docs.
- Tests use made-up data only. The owner's real data lives on their phone.
- Keep `NSHealthUpdateUsageDescription` in Info.plist.
- The owner reads on a phone: send screenshots as PNG files, keep text short, and put any approval question
  in its own last paragraph.
- Name and logo: Uptempo, wordmark UPTEMPO. The mark is the owner's contour lines (inner ring, middle
  ring, outer arc, top arc), drawn once in `tools/art/uptempo-contours.json`; `tools/contour-mark.py`
  writes the apps' copies and `tools/uptempo-mark.mjs` reads it. Cream #F3F0E8 on ink #0A0A0A for the icon
  and launch, volt #D8FA36 kept for the widget mark; the wordmark is UPTEMPO in Archivo Bold Italic,
  narrow, as outlines (`tools/uptempo-word.py`): cream on the launch screen, white beside the mark on Train. Icon and launch art come from
  `tools/build-icon.mjs` and `tools/build-launch.mjs`. A side-by-side Swift build is "Uptempo β".
- Look ("Studio"): White and Studio Black themes, Inter at thin weights, a colour band per tab (`Tab.band`), 22px
  side gutter, short labels. White words on the band (`theme.on(tab)`), black on
  Plan's lime. The bands are the owner's poster colours, the same strength in both themes, and each has that
  poster's second colour (`Tab.pop`) for its buttons; only what is already filled takes it, never empty
  space. Black pills on the paper. Train's plan sits straight on the page, not on a card. Every tab's label, number, line and buttons sit at the same heights: use `BandHero` and `tabTop`
  (BandTop.swift), never a one-off layout. No icons on the cards. The loud ones (New best, Fuel, Sleep,
  Session done, share card) are the poster itself: white words, the picture and the main button in the second
  colour, the same in both themes (`Theme.moment`). Settings has no colour. Outlined buttons on a band are
  white (black on lime).
