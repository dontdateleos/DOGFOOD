import Foundation
import XCTest
@testable import Engine

/* Reads the answer files in spec/ at the repository root. Nothing here is typed by hand: the
   expected values are whatever tools/spec-dump.mjs took from the running app. */
enum Spec {
    static let root: URL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()   // Tests/EngineTests -> Engine
        .deletingLastPathComponent().deletingLastPathComponent()                              // native -> repo
    static func json(_ file: String) -> [String: Any] {
        let data = try! Data(contentsOf: root.appendingPathComponent("spec/\(file)"))
        return try! JSONSerialization.jsonObject(with: data) as! [String: Any]
    }
    static func decode<T: Decodable>(_ any: Any?, as: T.Type = T.self) -> T? {
        guard let any, !(any is NSNull) else { return nil }
        let data = try! JSONSerialization.data(withJSONObject: any, options: [.fragmentsAllowed])
        return try? JSONDecoder().decode(T.self, from: data)
    }
    static let constants = json("constants.json")["constants"] as! [String: Any]
    static let library: ExerciseLibrary = {
        let libs = json("libraries.json")["libraries"] as! [String: Any]
        let raw = libs["EXERCISE_LIBRARY"] as! [String: Any]
        var out: [String: LibraryExercise] = [:]
        for (k, v) in raw { if let e = decode(v, as: LibraryExercise.self) { out[k] = e } }
        return ExerciseLibrary(out)
    }()
    static func num(_ any: Any?) -> Double? { (any as? NSNumber)?.doubleValue }
}

/// A list of named failures, so one run shows every case that is off rather than the first.
final class Misses {
    var lines: [String] = []
    func check(_ ok: Bool, _ what: @autoclosure () -> String) { if !ok { lines.append(what()) } }
    func assertNone(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssert(lines.isEmpty, "\n" + lines.joined(separator: "\n"), file: file, line: line)
    }
}
