import Foundation
import XCTest
@testable import StoreCore

final class JSONTests: XCTestCase {
    func testNumbersKeepTheirText() throws {
        let text = #"[0.1,1e+21,1e21,-0,100,100.0,1E-7,2.5e-8,123456789012345680000,0.000001,-12.50]"#
        let v = try JSONParser.parse(text)
        XCTAssertEqual(JSONWriter.compact(v), text)
    }

    func testJavaScriptNumberFormat() {
        let cases: [(Double, String)] = [
            (0, "0"), (-0.0, "0"), (100, "100"), (0.1, "0.1"), (1e21, "1e+21"), (1e20, "100000000000000000000"),
            (1e-7, "1e-7"), (1e-6, "0.000001"), (2.5e-8, "2.5e-8"), (123456789012345680000, "123456789012345680000"),
            (6.18859649122807, "6.18859649122807"), (-1.5, "-1.5"), (5e-324, "5e-324"),
            (1.7976931348623157e308, "1.7976931348623157e+308"), (78.75, "78.75"), (1.1, "1.1"), (1e16, "10000000000000000"),
            (1781645400000, "1781645400000"), (0.30000000000000004, "0.30000000000000004"), (1.5e300, "1.5e+300"),
        ]
        for (d, s) in cases { XCTAssertEqual(JSNumber.format(d), s, "\(d)") }
    }

    func testStringsEscapeLikeJavaScript() throws {
        let raw = "a/b \"q\" back\\slash \u{08}\u{0C}\n\r\t bell\u{07} nul\u{00} \u{1F} del\u{7F} line\u{2028}sep\u{2029} café 日本 🏃"
        var s = ""
        JSONWriter.quote(raw, into: &s)
        XCTAssertEqual(s, "\"a/b \\\"q\\\" back\\\\slash \\b\\f\\n\\r\\t bell\\u0007 nul\\u0000 \\u001f del\u{7F} line\u{2028}sep\u{2029} café 日本 🏃\"")
        XCTAssertEqual(try JSONParser.parse(s), .string(raw))
        // Escapes JavaScript would not write still read correctly.
        XCTAssertEqual(try JSONParser.parse(#""\/\u00e9\ud83c\udfc3""#), .string("/é🏃"))
        XCTAssertEqual(try JSONParser.parse(#""\ud800x""#), .string("\u{FFFD}x"))
    }

    func testStrictLikeJSONParse() {
        for bad in ["", "01", "1.", ".5", "+1", "NaN", "'a'", "[1,]", "{\"a\":1,}", "{a:1}", "\"a\nb\"", "tru", "1 2", "balanced", "off", "2026-06-15T00:00:00Z"] {
            XCTAssertThrowsError(try JSONParser.parse(bad), bad)
        }
        for good in [" 1 ", "\t\"x\"\n", "1990", "-0", "1e400", "null", "{}", "[]"] {
            XCTAssertNoThrow(try JSONParser.parse(good), good)
        }
    }

    /// A file nested without end fails like any other bad file; it does not run the stack out.
    func testNestingHasALimit() throws {
        func nest(_ n: Int, _ open: String, _ close: String, _ mid: String) -> String {
            String(repeating: open, count: n) + mid + String(repeating: close, count: n)
        }
        XCTAssertNoThrow(try JSONParser.parse(nest(60, "[", "]", "1")))
        XCTAssertNoThrow(try JSONParser.parse(nest(64, "[", "]", "1")))
        XCTAssertNoThrow(try JSONParser.parse(nest(32, "{\"a\":[", "]}", "1")))
        XCTAssertThrowsError(try JSONParser.parse(nest(65, "[", "]", "1"))) { XCTAssertEqual(($0 as? JSONParseError)?.reason, "nested too deep") }
        XCTAssertThrowsError(try JSONParser.parse(nest(33, "{\"a\":[", "]}", "1")))
        XCTAssertThrowsError(try JSONParser.parse(String(repeating: "[", count: 100_000)))
        XCTAssertThrowsError(try JSONParser.parse(String(repeating: "{\"a\":", count: 100_000)))
        XCTAssertThrowsError(try JSONParser.parse(bytes: Array(String(repeating: "[", count: 100_000).utf8)))
        XCTAssertThrowsError(try BackupFile(data: Data(String(repeating: "[", count: 100_000).utf8)))
        // Wide is fine: the limit is on depth, not on how much there is.
        let wide = "[" + Array(repeating: "[[1],{\"a\":[2]}]", count: 5000).joined(separator: ",") + "]"
        XCTAssertEqual(try JSONParser.parse(wide).array?.count, 5000)
    }

    func testKeyOrder() throws {
        let text = #"{"b":1,"10":2,"a":3,"2":4,"01":5,"4294967295":6,"4294967294":7}"#
        XCTAssertEqual(JSONWriter.compact(try JSONParser.parse(text)), text)
        XCTAssertEqual(JSONWriter.compact(try JSONParser.parse(text, keyOrder: .javascript)),
                       #"{"2":4,"10":2,"4294967294":7,"b":1,"a":3,"01":5,"4294967295":6}"#)
        // A repeated key keeps its first place and its last value, as JSON.parse does.
        XCTAssertEqual(JSONWriter.compact(try JSONParser.parse(#"{"a":1,"b":2,"a":3}"#)), #"{"a":3,"b":2}"#)
    }

    func testPrettyLayoutMatchesStringify() throws {
        let v = try JSONParser.parse(#"{"a":[],"b":{},"c":[1,{"d":null}],"e":"x"}"#)
        XCTAssertEqual(JSONWriter.pretty(v), "{\n  \"a\": [],\n  \"b\": {},\n  \"c\": [\n    1,\n    {\n      \"d\": null\n    }\n  ],\n  \"e\": \"x\"\n}")
    }
}

final class BackupFileTests: XCTestCase {
    /// An untouched round trip of the sample export is byte for byte the same.
    func testSampleRoundTripIsByteIdentical() throws {
        let f = try BackupFile(data: Fixtures.sampleData)
        XCTAssertGreaterThan(f.keys.count, 150)
        XCTAssertEqual(f.data(), Fixtures.sampleData)
    }

    func testTrailingNewlineAndBOMSurvive() throws {
        let text = "\u{FEFF}{\n  \"a\": 1\n}\n"
        let f = try BackupFile(data: Data(text.utf8))
        XCTAssertEqual(f.data(), Data(text.utf8))
        XCTAssertThrowsError(try BackupFile(text: "[1]"))
    }

    /// Bare strings come back as the same stored string; numbers and JSON strings too.
    func testRawValuesSurvive() throws {
        let f = Fixtures.sample
        XCTAssertEqual(BackupFile.rawString(f["settings:goalProfile"]!), "balanced")
        XCTAssertEqual(BackupFile.storageString(for: f["settings:goalProfile"]!), "balanced")
        XCTAssertEqual(BackupFile.storageString(for: f["settings:haptics"]!), "off")
        XCTAssertEqual(f["settings:birthYear"], .number(JSONNumber(text: "1990")))
        XCTAssertEqual(BackupFile.storageString(for: f["settings:birthYear"]!), "1990")
        let raws = f.entries.members.filter { BackupFile.rawString($0.value) != nil }
        XCTAssertGreaterThanOrEqual(raws.count, 15)
        for m in f.entries.members {
            let stored = BackupFile.storageString(for: m.value)
            XCTAssertEqual(BackupFile.backupValue(fromStorage: stored), m.value, m.key)
        }
        // A value that only looks like a raw tag is not one unless its __raw is a string.
        XCTAssertEqual(BackupFile.storageString(for: try JSONParser.parse(#"{"__raw":1}"#)), #"{"__raw":1}"#)
        // What the app's export does with stored strings.
        let fromLS = BackupFile.fromStorage([("a", "balanced"), ("b", "{\"x\":1}"), ("snapshot:1", "{}"), ("c", "\"s\""),
                                             (KeyCatalog.loginKey, "{}")], exportedAt: 1781645400000)
        XCTAssertEqual(fromLS.keys, ["a", "b", "c", "settings:lastExport"])
        XCTAssertEqual(fromLS["c"], .string("s"))
        XCTAssertEqual(JSONWriter.compact(fromLS["settings:lastExport"]!), #"{"at":1781645400000}"#)
    }

    func testNoLoginKeyInTheSample() {
        XCTAssertNil(Fixtures.sample[KeyCatalog.loginKey])
        XCTAssertFalse(Fixtures.sample.keys.contains { $0.hasPrefix("snapshot:") })
    }
}

final class KeyCatalogTests: XCTestCase {
    /// Every key in the sample belongs to a known family.
    func testEveryKeyInTheSampleIsClassified() {
        let unknown = Fixtures.sample.keys.filter { KeyCatalog.family(of: $0) == KeyCatalog.unknown }
        XCTAssertEqual(unknown, [])
    }

    /// The sample touches every family the catalog has, bar the ones the app cannot leave in an
    /// export (the login, snapshots, sessionStorage, legacy keys it removes on sight).
    func testSampleCoversTheCatalog() {
        let seen = Set(Fixtures.sample.keys.map { KeyCatalog.family(of: $0).pattern })
        let notExpected: Set<String> = [KeyCatalog.loginKey, "snapshot:<ms>", "dogfood:autoUpdatedTo", "import:result", "bk:reloaded",
                                        "collapsed:cooldown", "collapsed:epoch", "ground", "studio:*"]
        let missing = KeyCatalog.families.map(\.pattern).filter { !seen.contains($0) && !notExpected.contains($0) }
        XCTAssertEqual(missing, [])
    }

    /// Every key family STORAGE.md names lands in a catalog family, and every catalog family is
    /// one STORAGE.md names.
    func testEveryFamilyInStorageDocIsCovered() {
        let patterns = StorageDoc.keyPatterns(Fixtures.storageDoc)
        XCTAssertGreaterThan(patterns.count, 120, "the doc reader found too few patterns")
        var misses: [String] = []
        for p in patterns {
            let key = StorageDoc.example(of: p)
            if KeyCatalog.family(of: key) == KeyCatalog.unknown { misses.append("\(p) -> \(key)") }
        }
        XCTAssertEqual(misses, [])
        let documented = Set(patterns)
        XCTAssertEqual(KeyCatalog.families.map(\.pattern).filter { !documented.contains($0) }, [])
    }

    func testDispositions() {
        func d(_ k: String) -> Disposition { KeyCatalog.family(of: k).disposition }
        XCTAssertEqual(d(KeyCatalog.loginKey), .drop)
        XCTAssertEqual(d("entry:2026-03-04"), .migrate)
        XCTAssertEqual(d("entry:"), .skip)
        XCTAssertEqual(d("practice:settings"), .migrate)
        XCTAssertEqual(KeyCatalog.family(of: "practice:settings").id, "settings")
        XCTAssertEqual(KeyCatalog.family(of: "practice:2026-03-04").id, "practice")
        XCTAssertEqual(KeyCatalog.family(of: "autoAdjust:deload:2026-03-02").id, "autoAdjustDeload")
        XCTAssertEqual(KeyCatalog.family(of: "mind:run").id, "device")
        XCTAssertEqual(KeyCatalog.family(of: "mind:2026-03-04").id, "mind")
        XCTAssertEqual(d("collapsed:warmup"), .skip)
        XCTAssertEqual(d("collapsed:recovery"), .drop)
        XCTAssertEqual(d("settings:somethingNew"), .carry)
        XCTAssertEqual(d("studio:mode"), .map)
        XCTAssertEqual(KeyCatalog.family(of: "plan:2026-03-04").id, "planTypes")
        XCTAssertEqual(KeyCatalog.family(of: "planSummary:2026-03-02").id, "planSummary")
        let t = KeyCatalog.info("training:2026-03-04:1772600000000")
        XCTAssertEqual(t.date, "2026-03-04"); XCTAssertEqual(t.rest, "1772600000000")
        XCTAssertEqual(KeyCatalog.info("training:2026-03-04:r easy 3").rest, "r easy 3")
        XCTAssertEqual(KeyCatalog.info("weekplan:2026-03-04:pm").rest, "pm")
        XCTAssertEqual(KeyCatalog.info("injury:1772000000000").rest, "1772000000000")
        XCTAssertEqual(KeyCatalog.info("nextkg:back squat").rest, "back squat")
        XCTAssertNil(KeyCatalog.info("settings:units").date)
    }
}

/// Reads the key patterns out of STORAGE.md: the code spans in the first cell of each table
/// row, and the keys (not the values, which sit in brackets or after "=") in the paragraphs of
/// the sections that list keys in running text.
enum StorageDoc {
    static let proseSections = ["### Backup and dev", "### Device UI prefs", "### Sync and cloud backup", "### sessionStorage", "### Legacy"]

    static func keyPatterns(_ doc: String) -> [String] {
        var out: [String] = []
        var prose: String? = nil      // the running text of a key-listing section, read at its end
        for line in doc.components(separatedBy: "\n") + ["#"] {
            if line.hasPrefix("#") {
                if let p = prose { out += spans(p, topLevelOnly: true) }
                prose = proseSections.contains { line.hasPrefix($0) } ? "" : nil
                continue
            }
            if line.hasPrefix("| `") || line.hasPrefix("| 24 device") {
                out += spans(firstCell(line), topLevelOnly: false)
            } else if prose != nil {
                prose! += line + "\n"
            }
        }
        var seen = Set<String>()
        return out.filter { seen.insert($0).inserted }
    }

    /// The first cell of a table row; `\|` is a pipe inside the cell.
    static func firstCell(_ line: String) -> String {
        var cell = "", prev: Character = " "
        for c in line.dropFirst(1) {
            if c == "|" && prev != "\\" { break }
            cell.append(c); prev = c
        }
        return cell.replacingOccurrences(of: "\\|", with: "|")
    }

    /// Code spans; with `topLevelOnly`, only those outside brackets and not just after "= ".
    static func spans(_ text: String, topLevelOnly: Bool) -> [String] {
        var out: [String] = [], depth = 0, inCode = false, cur = "", before = ""
        for c in text {
            if c == "`" {
                if inCode {
                    let after = before.trimmingCharacters(in: .whitespaces)
                    if !topLevelOnly || (depth == 0 && !after.hasSuffix("=")) { out.append(cur) }
                    cur = ""; before = ""
                }
                inCode.toggle(); continue
            }
            if inCode { cur.append(c); continue }
            before.append(c)
            if c == "(" { depth += 1 } else if c == ")" { depth = max(0, depth - 1) }
        }
        return out
    }

    /// A concrete key for a pattern: placeholders filled in.
    static func example(of pattern: String) -> String {
        var s = "", inPh = false, ph = ""
        for c in pattern {
            if c == "<" { inPh = true; ph = ""; continue }
            if c == ">" {
                inPh = false
                let first = ph.split(separator: "|").first.map(String.init) ?? ph
                switch first {
                case "date", "monday", "blockStart": s += "2026-03-02"
                case "am", "warmup": s += first
                default: s += "x1"
                }
                continue
            }
            if inPh { ph.append(c) } else { s.append(c) }
        }
        return s.replacingOccurrences(of: "*", with: "zzAny")
    }
}

final class ViewTests: XCTestCase {
    func records(_ family: String) -> [(String, JSONValue)] {
        Fixtures.sample.entries.members.filter { KeyCatalog.family(of: $0.key).id == family }.map { ($0.key, $0.value) }
    }

    /// Every record of each typed kind decodes with no documented field unread, and the view
    /// gives back exactly the value it was made from.
    func testViewsDecodeEveryRecord() {
        var misses: [String] = [], unknown: [String: Set<String>] = [:]
        for fam in Views.families where fam != "settings" {
            let recs = records(fam)
            XCTAssertFalse(recs.isEmpty, "no \(fam) records in the sample")
            for (k, v) in recs {
                guard let issues = Views.issues(family: fam, value: v) else { misses.append("\(k): not an object"); continue }
                misses += issues.map { "\(k): \($0)" }
            }
        }
        for (k, v) in records("training") {
            let t = TrainingView(v)!
            XCTAssertEqual(t.value, v, k)
            unknown["training", default: []].formUnion(t.unknownFields)
            for e in t.exercises { XCTAssertNotNil(e.name, k) }
        }
        for (k, v) in records("entry") { XCTAssertEqual(EntryView(v)!.value, v, k); unknown["entry", default: []].formUnion(EntryView(v)!.unknownFields) }
        for (k, v) in records("weekplan") {
            let w = WeekPlanView(v)!
            XCTAssertEqual(w.value, v, k)
            XCTAssertNotNil(w.type, k)
            if w.type == "strength" { unknown["weekplan.strength", default: []].formUnion(StrengthPlanView(json: w.details).unknownFields) }
            if w.type == "run" { unknown["weekplan.run", default: []].formUnion(RunPlanView(json: w.details).unknownFields) }
            if w.type == "mobility" { unknown["weekplan.mobility", default: []].formUnion(MobilityPlanView(json: w.details).unknownFields) }
        }
        XCTAssertEqual(misses, [])
        // Not a failure: fields the views do not name yet (kept untouched all the same).
        for (k, v) in unknown.sorted(by: { $0.key < $1.key }) where !v.isEmpty { print("unnamed fields in \(k): \(v.sorted())") }
    }

    func testSettingsDecode() {
        var misses: [String] = []
        let settings = records("settings")
        XCTAssertGreaterThan(settings.count, 40)
        for (k, v) in settings where KeyCatalog.family(of: k).pattern != "settings:*" {
            let sv = SettingView(key: k, value: v)
            XCTAssertNotNil(sv.shape, "\(k) has no documented shape")
            misses += sv.issues()
        }
        XCTAssertEqual(misses, [])
        let s = Dictionary(uniqueKeysWithValues: settings)
        XCTAssertEqual(SettingView(key: "settings:goalProfile", value: s["settings:goalProfile"]!).bare, "balanced")
        XCTAssertEqual(SettingView(key: "settings:birthYear", value: s["settings:birthYear"]!).bare, "1990")
        XCTAssertEqual(SettingView(key: "settings:haptics", value: s["settings:haptics"]!).toggle, false)
        XCTAssertEqual(SettingView(key: "settings:workoutReminders", value: s["settings:workoutReminders"]!).toggle, true)
        let setup = TrainingSetupView(s["settings:trainingSetup"]!)!
        XCTAssertEqual(setup.availableDays, ["Mon", "Wed", "Fri", "Sat"])
        XCTAssertEqual(setup.sessionMinutes, 60)
    }

    /// Writing through a view changes only the field written: unknown fields stay, in place,
    /// and numbers the view did not change keep their text.
    func testPatchKeepsUnknownFields() throws {
        let (key, original) = records("training").first { (_, v) in v.object?["exercises"] != nil && v.object?["deload"] != nil }!
        var o = original.object!
        o["zzFromTheFuture"] = .object(JSONObject([("n", .number(JSONNumber(text: "1.50")))]))
        o["timestamp"] = .number(JSONNumber(text: "1.7814726e12"))
        var t = TrainingView(json: o)
        t.notes = "Changed"
        t.timestamp = 1.7814726e12           // same value: keeps its text
        var ex = t.exercises
        ex[0].weight = 107.5
        ex[0].json["zzExerciseExtra"] = .bool(true)
        t.exercises = ex
        t.slot = "pm"

        let after = t.json
        XCTAssertEqual(after.keys, o.keys, "\(key): fields moved")
        XCTAssertEqual(after["zzFromTheFuture"], o["zzFromTheFuture"])
        XCTAssertEqual(after["timestamp"], .number(JSONNumber(text: "1.7814726e12")))
        XCTAssertEqual(after["notes"], .string("Changed"))
        let e0 = after.objects("exercises")![0], o0 = o.objects("exercises")![0]
        XCTAssertEqual(e0.keys, o0.keys + ["zzExerciseExtra"])
        XCTAssertEqual(e0["weight"], .number(107.5))
        for k in o0.keys where k != "weight" { XCTAssertEqual(e0[k], o0[k], k) }
        for k in o.keys where !["notes", "exercises", "slot"].contains(k) { XCTAssertEqual(after[k], o[k], k) }

        // A flag stored as 1 stays a number when set; removing a field takes only that field.
        var entry = EntryView(json: JSONObject([("date", .string("2026-03-04")), ("unwell", .number(0)), ("x", .null)]))
        entry.unwell = true
        entry.steps = nil
        entry.durationHrs = 7.25
        XCTAssertEqual(JSONWriter.compact(entry.value), #"{"date":"2026-03-04","unwell":1,"x":null,"durationHrs":7.25}"#)

        var bare = SettingView(key: "settings:goalProfile", value: Fixtures.sample["settings:goalProfile"]!)
        bare.setBare("perform")
        XCTAssertEqual(BackupFile.storageString(for: bare.value), "perform")
        var year = SettingView(key: "settings:birthYear", value: Fixtures.sample["settings:birthYear"]!)
        year.setBare("1991")
        XCTAssertEqual(year.value, .number(1991))
    }
}

final class MigrationTests: XCTestCase {
    /// Import then export gives the sample minus exactly the keys the catalog leaves out.
    func testRoundTripLosesOnlyTheDroppedKeys() {
        let (records, report) = Migration.records(from: Fixtures.sample)
        XCTAssertEqual(Set(report.leftOut), Fixtures.sampleLeftOut)
        XCTAssertEqual(Set(report.skipped), ["collapsed:warmup", "entry:"])
        XCTAssertEqual(report.unknown, [])
        let out = Migration.backupFile(from: records)
        var expected = Fixtures.sample
        for k in Fixtures.sampleLeftOut { expected[k] = nil }
        XCTAssertEqual(out.entries, expected.entries)
        XCTAssertEqual(out.text(), expected.text())
        XCTAssertEqual(report.imported + report.leftOut.count, Fixtures.sample.keys.count)

        // Training sessions keep their key suffix as a legacy id.
        let t = records.first { $0.key.hasPrefix("training:") && $0.key.hasSuffix(":s11") }
        XCTAssertEqual(t?.legacyId, "s11")
        XCTAssertEqual(t?.family, "training")
    }

    func testRoundTripIsAFixedPoint() throws {
        let once = Migration.backupFile(from: Migration.records(from: Fixtures.sample).records)
        let twice = Migration.backupFile(from: Migration.records(from: once).records)
        XCTAssertEqual(once.data(), twice.data())
        // And through the stored payload text.
        let viaPayload = try Migration.records(from: Fixtures.sample).records.map {
            LegacyRecord(key: $0.key, value: try JSONParser.parse($0.payload), position: $0.position)
        }
        XCTAssertEqual(Migration.backupFile(from: viaPayload).data(), once.data())
    }

    /// A real phone's export, dropped at native/Engine/Tests/Private/export.json (gitignored).
    /// Skips when the file is not there.
    func testPrivateExportRoundTrip() throws {
        guard FileManager.default.fileExists(atPath: Fixtures.privateExportURL.path) else {
            throw XCTSkip("no private export at native/Engine/Tests/Private/export.json")
        }
        let data = try Data(contentsOf: Fixtures.privateExportURL)
        let file = try BackupFile(data: data)
        XCTAssertEqual(file.data(), data, "the file does not come back byte for byte")
        let (records, report) = Migration.records(from: file)
        print("private export: \(file.keys.count) keys, \(report.imported) imported, \(report.dropped.count) dropped, \(report.skipped.count) skipped")
        if !report.unknown.isEmpty { print("unknown keys (carried): \(report.unknown)") }
        var expected = file
        for k in report.leftOut { expected[k] = nil }
        XCTAssertEqual(Migration.backupFile(from: records).data(), expected.data())
        var misses: [String] = []
        for r in records {
            if let issues = Views.issues(family: r.family, value: r.value) { misses += issues.map { "\(r.key): \($0)" } }
            if r.family == "settings" { misses += SettingView(key: r.key, value: r.value).issues() }
        }
        XCTAssertEqual(misses, [], "documented fields that did not read as their type")
    }
}

/* The first launch into a store that already holds records (an earlier launch could not read
   the old app's files and the first run was answered): only missing keys are added. */
final class FirstLaunchMergeTests: XCTestCase {
    func testOnlyMissingKeysAreAdded() {
        let file = Fixtures.sample
        let all = Migration.records(from: file)
        let mine: Set<String> = ["settings:trainingSetup", "entry:2026-06-16", "goals:2026-06-17"]
        let (recs, report) = Migration.records(from: file, notIn: mine)
        XCTAssertEqual(Set(report.alreadyHere), mine.intersection(all.records.map(\.key)))
        XCTAssertFalse(recs.contains { mine.contains($0.key) })
        XCTAssertEqual(recs.count, all.records.count - report.alreadyHere.count)
        XCTAssertEqual(report.imported, recs.count)
        XCTAssertEqual(report.dropped, all.report.dropped)
        XCTAssertFalse(recs.contains { $0.key == KeyCatalog.loginKey })
    }
}
