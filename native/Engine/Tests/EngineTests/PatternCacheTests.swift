import XCTest
@testable import Engine

/* The planner's compiled patterns are shared by every plan being worked out, and Train works out its
   stack while the refresh works out its own: many threads at once must be safe. */
final class PatternCacheTests: XCTestCase {
    func testManyThreadsAtOnce() {
        DispatchQueue.concurrentPerform(iterations: 64) { t in
            for k in 0..<200 {
                let p = "^cache\(t % 8)x\(k)$"
                XCTAssertTrue(PlanRX.test(p, "cache\(t % 8)x\(k)"))
                XCTAssertFalse(PlanRX.test(p, "other", i: true))
            }
        }
    }
}
