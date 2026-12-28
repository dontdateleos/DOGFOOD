import Foundation
import Engine
import StoreCore

/// Screenshots and tests: Monday's session planned as lower body and not done (made-up sample).
public enum EaseDemo {
    public static func missed(records: RecordBag, day: AppDay) -> [RecordWrite] {
        let mon = Day.weekStart(day.today)
        var w: [RecordWrite] = records.keys(prefix: "training:\(mon):").map { (key: $0, value: nil) }
        guard var b = records.object("weekplan:\(Day.shift(mon, 7)):am"), var d = b.object("details") else { return w }
        d["workoutTag"] = .string("lower"); b["details"] = .object(d)
        w.append((key: "weekplan:\(mon):am", value: .object(b)))
        return w
    }
}
