# Data: the Swift app's store, and moving the old app's data into it

Step 2 of `PLAN.md`. Code: `native/Engine` (Swift package), targets `StoreCore`, `WebKitStorage`, `Store`.
Key families and fields: `STORAGE.md`.

## How it works

- **One record per old key.** The store (SwiftData, `Store/Store.swift`) holds a `StoredRecord` per key the
  old app stored. Each keeps the old key, the value exactly as it was (key order and number text kept), and
  typed fields for queries: family (`entry`, `training`, `weekplan`, …), the date in the key, the rest of
  the key (`legacyId`: a session's old id, a block's slot, an injury's id) and a new UUID.
- **Typed views.** Screens read and edit records through views in `StoreCore/Views.swift` (`EntryView`,
  `TrainingView`, `WeekPlanView`, `WeekMetaView`, `BodyMetricsView`, `GoalsView`, `InjuryView`, `FuelView`,
  `CondResultView`, `SettingView`). Reads forgive odd shapes ("45" for 45, 1 for true). A write changes
  only that field. Fields the view doesn't know about stay where they were.
- **Three ways in, one way out.** An export file (`BackupFile`), the old app's own storage on the final
  build's first launch (`WebKitLocalStorage`), or another Swift export. All go through
  `Migration.records(from:)`. Export (`StoreExporter.backupFile`) writes the old app's format back out, in
  the original key order. The old app's Bulk Import can read it.
- **The file format.** `JSON.stringify(data, null, 2)`, key → stored value. Values that aren't JSON are
  written as `{"__raw": "…"}`. An untouched file comes back byte for byte.

## What is kept, mapped, dropped

From `StoreCore/KeyCatalog.swift`. A test checks it against every key family in `STORAGE.md`.

| Disposition | Keys | Why |
|---|---|---|
| migrate | the 25 record kinds (`entry`, `training`, `weekplan`, …), `emphasis:history`, the chosen settings, the engine's learned settings | the Swift app reads them |
| today only | `todayAdjustment`, `exFlags`, `chargeWoke`, `morningAsked`, `logdraft`, `logging`, `drills:` | day state. Kept as is; the app reads only today's |
| rebuild | `planned_session`, `sessionSummary`, `planSummary`, `health:vo2`, `settings:hrvSource`, `settings:sleepNeed` | caches. Kept so a round trip loses nothing; the app can work them out again |
| carry | `celebrated:`, `celebrate-state:`, `weekreview:seen:`, `settings:disclaimer`, `settings:weekRecap`, `masthead`, `df_plates`, any other `settings:` key, any unknown key | flags and values the app may not use yet. Kept as is |
| map | `studio:mode`, `studio:tabcolour`, `studio:contours`, `appearance:textScale`, `appearance:highContrast` | kept as is. The screens step reads them into the app's own preferences |
| drop | `sync:*`, `bk:*`, `snapshot:`, `testdata:seeded`, `scoreLog:`, `plan:<date>`, `settings:lastExport`, `updateValidator`, `nativeHealthLastSync`, `nativeHealthAuth`, `healthWriteDenied`, `healthWeightSeen`, the other device UI state (`eyes:*`, `collapsed:`, timers, `installKey`, …) | sync and backup bookkeeping, diagnostics, runtime state, dead keys |
| skip | `entry:` (undated), `collapsed:warmup`, `collapsed:cooldown`, `collapsed:epoch` | the old app deletes these on sight |

Dropped and skipped keys are listed in the import report (`ImportReport`, also saved as an `ImportRun`).

**The login key `sync:cloud:session` is never read.** The old app's export already leaves it out. Reading
the old app's storage, its row is passed over before its value is touched. The importer and exporter
both refuse it.

## The old app's own storage (final build only)

The final build ships under `com.touringgroup.dogfood`, so it sees the old web view's localStorage for
`capacitor://localhost`. Capacitor's default; `capacitor.config.json` sets no scheme or host. Either:

- `Library/WebKit/WebsiteData/LocalStorage/capacitor_localhost_0.localstorage` (older WebKit), or
- `Library/WebKit/WebsiteData/Default/<hash>/<hash>/LocalStorage/localstorage.sqlite3` (newer). The
  `origin` file in the hash folder names the origin.

Both have `ItemTable(key, value)`, with values in UTF-16LE. The file is copied and the copy is read, so the
import never touches the original. `StoreImporter.importFromOldAppOnFirstLaunch()` does this once.

The old files still hold the old app's records and its old login, so they do not stay for good: Start
fresh removes them, and so does the first launch thirty days after the import worked
(`WebKitLocalStorage.leftovers`, `leftoversDue`; the import's time is its `ImportRun`). Never before an
import. After that, an older build installed over this one starts empty.

## Tests

`cd native/Engine && swift test`. The sample is `spec/backup-sample.json`: a made-up history touching
every key family, exported by the app's own Export button (`tools/spec-backup.js`, run by
`node tools/spec-dump.mjs`, or `--backup-only` for just this file).

- Linux and macOS (`StoreCoreTests`): JSON numbers, escapes and key order as JavaScript writes them. The
  sample comes back byte for byte. Every key in it, and every family in STORAGE.md, is in the catalog.
  Every record of each typed kind reads with no documented field unread, and a patch keeps unknown
  fields. Import → export is the sample minus exactly the listed dropped keys, and a fixed point. A
  made-up WebKit localStorage file in both layouts reads back as the sample.
- macOS only (`StoreTests`, SwiftData, in-memory): the same round trips through SwiftData, re-import in
  place, an edit through a view, and first-launch import from a made-up WebKit file. Each gives the same
  records as the export file and only imports once.

## Trying a real phone's export

1. On the phone: Settings → Backup & Restore → Export all data → Save to Files.
2. Put it at `native/Engine/Tests/Private/export.json`. That folder is gitignored: never commit it.
3. Linux: `swift test --filter testPrivateExportRoundTrip`. macOS: also
   `swift test --filter testPrivateExportThroughTheStore`.

The tests skip when the file isn't there. They check:

- the file comes back byte for byte;
- the round trip loses only the dropped keys;
- every documented field reads as its type.

They print the counts and any unknown keys.

## Known limits

- A number stored in a non-standard way (say `1.50` as a bare setting) keeps that text. The old app's
  export would write `1.5`. Nothing is lost; the bytes can differ from what the old app would write.
- A lone UTF-16 surrogate in a string becomes U+FFFD. JavaScript allows these, but the app never writes
  them.
- No `#Index` on the record's typed fields: that needs iOS 18. Only `key` is unique.
- Typed views don't name every field the planner writes. Unknown fields are kept and listed by the view
  test.
