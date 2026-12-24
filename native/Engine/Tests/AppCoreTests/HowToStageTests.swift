import XCTest
@testable import AppCore
import Engine

final class HowToStageTests: XCTestCase {
    static let content = TrainTests.content

    func testFaultShowsWhatTheWordsName() throws {
        let t = FiguresTests.tables
        var posed = 0, ringed = 0, frontFault = 0
        for id in Self.content.libraryOrder {
            guard let name = Self.content.library.byId[id]?.name, let fig = t.figure(for: name) else { continue }
            let h = HowTo(name: name, content: Self.content)
            let s = HowToStage(howTo: h, figure: fig, tables: t)
            XCTAssertEqual(s.faultJoint?.rawValue, h.fault.joint, id)
            if s.faultPosed {
                posed += 1
                XCTAssertEqual(t.faultJoint(fig, view: s.faultView), s.faultJoint, id)
                if s.faultView == .front { frontFault += 1; XCTAssertTrue(t.hasFront(fig), id) }
            } else { ringed += 1 }
            // The ring always has somewhere to go.
            XCTAssertNotNil(t.point(fig, try XCTUnwrap(s.faultJoint), k: 1, view: s.faultView, form: s.faultPosed ? .fault : .right), id)
            if s.hasFront { XCTAssertNotNil(h.front, id) }
        }
        print("HOWTOSTAGE posed \(posed) ringed \(ringed) front \(frontFault)")
        XCTAssertGreaterThan(posed, 40)
    }

    func testBackSquatFaultIsFromTheFront() throws {
        let t = FiguresTests.tables
        let h = HowTo(name: "Back Squat", content: Self.content)
        let s = HowToStage(howTo: h, figure: try XCTUnwrap(t.figure(for: "Back Squat")), tables: t)
        XCTAssertEqual(s.faultJoint, .knee); XCTAssertEqual(s.faultView, .front); XCTAssertTrue(s.faultPosed); XCTAssertTrue(s.hasFront)
    }
}
