import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* purgeStalePlans on the sample plus made-up planned days, against what the web's own
   purgeStalePlans left in storage (tools: a probe run on the frozen sample day). */
final class PurgeStaleTests: XCTestCase {
    func check(_ extra: String, removed: Int, expect: [String: String]) throws {
        var bag = RecoverFuelTests.records
        guard case .object(let o) = try JSONParser.parse(extra) else { return XCTFail() }
        for m in o.members { bag.set(m.key, m.value) }
        let w = ProgramMore.purgeStale(day: TrainTests.day, records: bag, content: RecoverFuelTests.content)
        for (k, v) in w { bag.set(k, v) }
        XCTAssertEqual(Set(w.map(\.key)).count, w.count)
        for (k, text) in expect { XCTAssertEqual(bag[k].map(JSONWriter.compact), text, k) }
        // Only weekplan and planned_session keys move, and only on the days after today.
        for (k, _) in w { XCTAssertTrue(k.hasPrefix("weekplan:2026-06-2") || k.hasPrefix("planned_session:2026-06-2"), k) }
        XCTAssertEqual(removed > 0, !w.isEmpty)
    }

    func test_ladder_riders() throws {
        try check("{\"weekplan:2026-06-23:am\":{\"type\":\"strength\",\"details\":{\"workoutTag\":\"upper\",\"exercises\":[{\"name\":\"Pull-up: Negatives\",\"sets\":3,\"reps\":5},{\"name\":\"Bench Press\",\"sets\":3,\"reps\":8,\"exerciseId\":\"bench_press\"},{\"name\":\"Tibialis Raise\",\"sets\":2,\"reps\":15},{\"name\":\"Nordic Hamstring Curl\",\"sets\":2,\"reps\":5,\"injuryFlagged\":true}]}},\"weekplan:2026-06-25:pm\":{\"type\":\"strength\",\"details\":{\"workoutTag\":\"full_body\",\"exercises\":[{\"name\":\"Box Jump\",\"sets\":3,\"reps\":5},{\"name\":\"Back Squat\",\"sets\":3,\"reps\":5}]}},\"weekplan:2026-06-29:am\":{\"type\":\"strength\",\"details\":{\"workoutTag\":\"push\",\"exercises\":[{\"name\":\"Planche: Tuck\",\"sets\":3,\"reps\":5}]}},\"weekplan:2026-06-16:am\":{\"type\":\"strength\",\"details\":{\"workoutTag\":\"upper\",\"exercises\":[{\"name\":\"Pull-up: Negatives\"},{\"name\":\"Bench Press\"}]}}}", removed: 2, expect: ["weekplan:2026-06-23:am": "{\"type\":\"strength\",\"details\":{\"workoutTag\":\"upper\",\"exercises\":[{\"name\":\"Bench Press\",\"sets\":3,\"reps\":8,\"exerciseId\":\"bench_press\"},{\"name\":\"Nordic Hamstring Curl\",\"sets\":2,\"reps\":5,\"injuryFlagged\":true}]}}", "planned_session:2026-06-23": "{\"date\":\"2026-06-23\",\"exercises\":[{\"name\":\"Bench Press\",\"sets\":3,\"reps\":8,\"exerciseId\":\"bench_press\"},{\"name\":\"Nordic Hamstring Curl\",\"sets\":2,\"reps\":5,\"injuryFlagged\":true}],\"workoutTag\":\"upper\"}", "weekplan:2026-06-29:am": "{\"type\":\"strength\",\"details\":{\"workoutTag\":\"push\",\"exercises\":[{\"name\":\"Planche: Tuck\",\"sets\":3,\"reps\":5}]}}", "weekplan:2026-06-16:am": "{\"type\":\"strength\",\"details\":{\"workoutTag\":\"upper\",\"exercises\":[{\"name\":\"Pull-up: Negatives\"},{\"name\":\"Bench Press\"}]}}", "weekplan:2026-06-25:pm": "{\"type\":\"strength\",\"details\":{\"workoutTag\":\"full_body\",\"exercises\":[{\"name\":\"Box Jump\",\"sets\":3,\"reps\":5},{\"name\":\"Back Squat\",\"sets\":3,\"reps\":5}]}}"])
    }

    func test_hypertrophy() throws {
        try check("{\"goals:2026-06-17\":{\"date\":\"2026-06-17\",\"list\":[{\"type\":\"hypertrophy\",\"role\":\"main\",\"detail\":\"Size\"}],\"skillGoals\":[{\"category\":\"exercise\",\"skill\":\"pullup\",\"levelIndex\":1,\"isMaintenance\":false}]},\"weekplan:2026-06-23:am\":{\"type\":\"strength\",\"details\":{\"workoutTag\":\"pull\",\"exercises\":[{\"name\":\"Pull-up: Negatives\",\"sets\":3,\"reps\":5},{\"name\":\"Box Jump\",\"sets\":3,\"reps\":5},{\"name\":\"Barbell Row\",\"sets\":3,\"reps\":8},{\"name\":\"Calf Raise\",\"sets\":3,\"reps\":12}]}}}", removed: 3, expect: ["weekplan:2026-06-23:am": "{\"type\":\"strength\",\"details\":{\"workoutTag\":\"pull\",\"exercises\":[{\"name\":\"Pull-up: Negatives\",\"sets\":3,\"reps\":5},{\"name\":\"Barbell Row\",\"sets\":3,\"reps\":8}]}}", "planned_session:2026-06-23": "{\"date\":\"2026-06-23\",\"exercises\":[{\"name\":\"Pull-up: Negatives\",\"sets\":3,\"reps\":5},{\"name\":\"Barbell Row\",\"sets\":3,\"reps\":8}],\"workoutTag\":\"pull\"}"])
    }

    func testTheSampleHasNothingStale() {
        XCTAssertTrue(ProgramMore.purgeStale(day: TrainTests.day, records: RecoverFuelTests.records, content: RecoverFuelTests.content).isEmpty)
    }
}
