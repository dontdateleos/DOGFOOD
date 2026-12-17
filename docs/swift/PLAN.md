# Pacemade in Swift: the plan

Decided 2026-12-17: **option A**. Build a native SwiftUI app alongside the current one, reach parity, then
switch once. The current app (index.html in Capacitor) keeps shipping to TestFlight until the switch.

Each chat works on one step below. Start every chat by reading this file and `CLAUDE.md`, and end it by
updating the **Progress** log at the bottom.

## Decisions

| | Decision | Status |
|---|---|---|
| Approach | A: build alongside, switch once | decided |
| Platforms | iPhone only. Android would be a separate build later | to confirm |
| Current app | bug fixes only while the Swift app is built | to confirm |
| Minimum iOS | iOS 17 (Observation, SwiftData, Swift Charts, TipKit) | to confirm |
| Storage | SwiftData, a store file that can be exported and imported | proposed |
| Side by side | the Swift app ships to TestFlight under a separate id (`com.touringgroup.dogfood.native`, name "Pacemade β") so both install together; data moves by an export file | proposed |
| The switch | the final build goes out under `com.touringgroup.dogfood` and imports the old app's data on first launch | proposed |

## Where things live

```
native/                     the Swift app (new)
  Pacemade.xcodeproj         or project.yml (XcodeGen), so the project file is generated, not hand-merged
  Engine/                    Swift package: pure logic, no UI. Unit tests check it against spec/golden*.json
  App/                       SwiftUI screens, design tokens, motion
  Health/                    HealthKit reading and writing (ported from ios/App/App/HealthBridgePlugin.swift)
spec/                       the written rules and answer files the Swift engine must match
.github/workflows/native.yml   build + engine tests + simulator screenshots on GitHub's Macs
.github/workflows/native-testflight.yml   upload "Pacemade β" (only when told to ship)
```

There is no Mac in the cloud session. Compiles, tests and simulator screenshots run on GitHub Actions macOS
runners and come back as artifacts. The Linux session can build and test the `Engine` package itself
(Swift on Linux), so most logic work does not wait on CI.

## Steps

| # | Step | Size | Done when |
|---|---|---|---|
| 0 | Rules and answer files: extend `spec/` beyond the scores to plan generation, progression, load and Charge, time estimates, warm-up and cool-down, the illness check, the weekly review. Storage schema (33 data kinds, 28 settings). A cut list for the user to approve. Design tokens (colours, type, spacing, radii) from the Studio look | ~1 week | `spec/` regenerates byte for byte; the user has approved the cut list |
| 1 | `Engine` Swift package | 2–3 weeks | every golden file and the 22 scenarios pass in Swift |
| 2 | Data: SwiftData models, import from the old app's storage and from an export file, export back out. Tested on an export from a real phone | ~1 week | a round trip loses nothing |
| 3 | Screens, in this order: Train and the log sheet, rest timer, Recover, Fuel, Build and Track, Settings and onboarding | 4–6 weeks | each screen matched against the current app's screenshot |
| 4 | Motion: animations, confetti, haptics, the 230 exercise figures | 2–3 weeks | figure contact sheets match |
| 5 | Side by side on both phones, fix the gaps, then the switch | 1–2 weeks | the user says switch |

Things that become easy once native, for after the switch: rest timer as a Live Activity (lock screen and
Dynamic Island), home-screen widgets, a Watch app, an iCloud backup.

## Progress

- 2026-12-17: plan agreed. v.341 shipped (last web feature release). Removed 9 functions nothing called.
