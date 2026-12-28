import Foundation
import Engine
import StoreCore

/// Screenshots and tests: Monday's session planned as lower body and not done, today as upper body (made-up sample).
public enum EaseDemo {
    public static func missed(records: RecordBag, day: AppDay) -> [RecordWrite] {
        let mon = Day.weekStart(day.today)
        var w: [RecordWrite] = records.keys(prefix: "training:\(mon):").map { (key: $0, value: nil) }
        guard var b = records.object("weekplan:\(Day.shift(mon, 7)):am"), var d = b.object("details") else { return w }
        d["workoutTag"] = .string("lower"); b["details"] = .object(d)
        w.append((key: "weekplan:\(mon):am", value: .object(b)))
        // Today is upper body, so the day after is free for legs.
        if var t = records.object("weekplan:\(day.today):am"), var x = t.object("details") {
            x["workoutTag"] = .string("upper"); t["details"] = .object(x)
            w.append((key: "weekplan:\(day.today):am", value: .object(t)))
        }
        return w
    }
}
