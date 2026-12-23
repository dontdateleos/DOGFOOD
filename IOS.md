# Signing and TestFlight

GitHub's Macs build, sign and upload the app; no Mac is needed. When to ship is in `CLAUDE.md`.

| Workflow | What it does |
|---|---|
| "Swift engine" (`native.yml`) | tests, and builds the app for the simulator. Signs and uploads nothing |
| "Send to TestFlight" (`testflight.yml`) | run by hand. `swift` archives and uploads `native/`, numbered 1000 + the run number; `status` only reads what App Store Connect says; `web` is the old app |
| "iPhone app" (`ios.yml`) | the old web app in its Capacitor shell, on pushes to `main` that touch it |

**Keys.** Three repository secrets: `ASC_KEY_ID`, `ASC_ISSUER_ID` and `ASC_KEY_P8`, one App Store Connect Team Key
(Admin role) shared with Print Run. The owner sets them in GitHub; they never go in the repo or a log.

**Certificates.** Every app on the team shares them, and Apple allows two distribution certificates. Revoking one
behind a build in review breaks that build, so `tools/asc-sign.mjs` never revokes one that any of the team's apps
has in review, and revokes nothing while there is room. Keep it that way.

**Widget.** It shares data with the app through the App Group `group.com.touringgroup.dogfood`, which must be ticked
on both `com.touringgroup.dogfood` and `com.touringgroup.dogfood.widget` at developer.apple.com (Apple's API can't do
it). Without it, "Send to TestFlight" builds the app without the widget and says so in its log.

**On a Mac.** `xcodegen generate` in `native/`, then open the project. For the old web app: `npm install`,
`npm run ios:sync`, `npm run ios:open`.

## Apple Health

Health is the only source: Oura and Garmin write to it, and the app reads it there. What it reads and how it picks
between devices is in `native/App/HealthReader.swift`; what it writes, in `HealthWriter.swift`. Two rules that are
easy to break: one sleep source a night, so a ring and a watch aren't added together, and never write over a day
the person typed in.
