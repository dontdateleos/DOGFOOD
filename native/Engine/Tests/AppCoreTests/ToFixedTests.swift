import XCTest
@testable import AppCore

/* AppCore's toFixed against Number.prototype.toFixed (node's answers). */
final class ToFixedTests: XCTestCase {
    func testAgainstJS() {
        let cases: [(Double, Int, String)] = [
            (65.55, 1, "65.5"), (1.005, 2, "1.00"), (2.25, 1, "2.3"), (1.45, 1, "1.4"), (8.345, 2, "8.35"), (-1.25, 1, "-1.3"),
            (0.5, 0, "1"), (2.5, 0, "3"), (-0.04, 1, "-0.0"), (1.15, 1, "1.1"), (2.675, 2, "2.67"), (10.235, 2, "10.23"),
            (0.045, 2, "0.04"), (123.456, 0, "123"), (99.95, 1, "100.0"),
        ]
        for (v, d, want) in cases { XCTAssertEqual(toFixed(v, d), want, "\(v).toFixed(\(d))") }
    }
}
