import Foundation
import Engine
import StoreCore

/* Each tab's model, kept ready so a tab switch never works one out on the main thread.

   A model is built from the records at one version and the clock at one minute (Charge drains
   through the day). The app builds every kept model off the main thread after each change to the
   records and each new minute (ModelStore.refresh), and a view only looks its model up:

   - the model for this version and minute: served;
   - one from an earlier minute, or from before a change the app made on its own (Apple Health, the
     account, a rule it applied): served as it is while the fresh one is worked out in the
     background (stale while revalidate), then swapped in;
   - one from before a change the user made (`floor`, raised by the app on each save): never
     served. The screen that saved builds it there and then, so it shows the save at once;
   - none yet (the first seconds after launch): built there and then.

   Models are value types; one is built on one thread and only read after. Thread-safe. */

/// Which records and which minute a model was built from. Later is greater.
public struct ModelStamp: Equatable, Comparable, Sendable {
    public var version: Int
    public var today: String
    /// Minutes since 1970.
    public var minute: Int
    public init(version: Int, day: AppDay) {
        self.version = version; today = day.today; minute = Whole.int((day.nowMs / 60_000).rounded(.down))
    }
    public static func < (a: ModelStamp, b: ModelStamp) -> Bool { (a.version, a.minute) < (b.version, b.minute) }
}

/// What a model is built from: the records, the day and minute, the app's content, and what the
/// score tabs share (today's readings, worked out once and only when a model asks for them).
public struct ModelInputs: @unchecked Sendable {
    public let day: AppDay
    public let records: RecordBag
    public let content: EngineContent
    public let stamp: ModelStamp
    /// Today's Charge, this morning's readiness and what the score has learned, as Train lays them on Today.
    public var charge: Double?
    public var readiness: Readiness.Result?
    public var learned: Readiness.Learned?
    private let box: ReadingsBox

    /// `reusing`: readings of the same records from an earlier minute (a clock tick reuses the
    /// readiness window; see Readings.init).
    public init(day: AppDay, records: RecordBag, content: EngineContent, version: Int, reusing: Readings? = nil,
                charge: Double? = nil, readiness: Readiness.Result? = nil, learned: Readiness.Learned? = nil) {
        self.day = day; self.records = records; self.content = content
        stamp = ModelStamp(version: version, day: day)
        self.charge = charge; self.readiness = readiness; self.learned = learned
        box = ReadingsBox { Readings(day: day, records: records, content: content, reusing: reusing) }
    }
    /// This morning's readiness and Charge for these records and this minute (built on first use).
    public var readings: Readings { box.value }
    /// Whether `readings` has been worked out yet.
    public var hasReadings: Bool { box.made }
}

private final class ReadingsBox: @unchecked Sendable {
    private let lock = NSLock()
    private var made_: Readings?
    private let make: () -> Readings
    init(_ make: @escaping () -> Readings) { self.make = make }
    var value: Readings {
        lock.lock(); defer { lock.unlock() }
        if let r = made_ { return r }
        let r = make(); made_ = r; return r
    }
    var made: Bool { lock.lock(); defer { lock.unlock() }; return made_ != nil }
}

public final class ModelStore: @unchecked Sendable {
    public typealias Build = @Sendable (ModelInputs) -> Any
    private struct Entry { var value: Any; var stamp: ModelStamp }
    private let lock = NSLock()
    private var entries: [String: Entry] = [:]
    private var builders: [String: Build] = [:]
    /// Keys built in every refresh (the tabs), in the order they are built.
    private var kept: [String] = []
    /// Keys whose model reads the day but not the minute, given the same readiness inputs: a clock
    /// tick that reused the readiness window carries them over instead of building them again.
    private var clockFree: Set<String> = []
    private var floor_ = 0
    private var syncBuilds_ = 0, backgroundBuilds_ = 0

    public init() {}

    /// A model older than this records version is never served (the user's own save).
    public var floor: Int {
        get { lock.lock(); defer { lock.unlock() }; return floor_ }
        set { lock.lock(); floor_ = max(floor_, newValue); lock.unlock() }
    }
    /// Models built where they were asked for (the main thread, in the app), and by refresh.
    public var syncBuilds: Int { lock.lock(); defer { lock.unlock() }; return syncBuilds_ }
    public var backgroundBuilds: Int { lock.lock(); defer { lock.unlock() }; return backgroundBuilds_ }
    public var builds: Int { syncBuilds + backgroundBuilds }

    /// The model for `key` at `stamp`, by the rules above. `stale` is true when an older one was
    /// served (the caller should start a refresh). `keep`: built in every refresh from now on.
    /// `peek`: a glance (the tab swipe's next page): any model there is served rather than built.
    public func value<T>(_ key: String, at stamp: ModelStamp, keep: Bool = false, peek: Bool = false,
                         inputs: () -> ModelInputs, build: @escaping @Sendable (ModelInputs) -> T) -> (value: T, stale: Bool) {
        lock.lock()
        builders[key] = { build($0) }
        if keep && !kept.contains(key) { kept.append(key) }
        let e = entries[key], floor = floor_
        lock.unlock()
        if let e, let v = e.value as? T {
            if e.stamp == stamp { return (v, false) }
            if e.stamp.version >= floor || peek { return (v, true) }
        }
        let v = build(inputs())
        lock.lock()
        syncBuilds_ += 1
        if (entries[key]?.stamp).map({ $0 <= stamp }) ?? true { entries[key] = Entry(value: v, stamp: stamp) }
        lock.unlock()
        return (v, false)
    }

    /// Says how `key` is built before anything asks for it (so the first background pass builds it).
    public func register<T>(_ key: String, keep: Bool = true, clockFree free: Bool = false, build: @escaping @Sendable (ModelInputs) -> T) {
        lock.lock(); defer { lock.unlock() }
        builders[key] = { build($0) }
        if keep && !kept.contains(key) { kept.append(key) }
        if free { clockFree.insert(key) }
    }

    /// The model for `key` only if it was built for exactly `stamp`'s records (any minute).
    /// What a screen writes back must come from the records as they are.
    public func current<T>(_ key: String, version: Int, as: T.Type = T.self) -> T? {
        lock.lock(); defer { lock.unlock() }
        guard let e = entries[key], e.stamp.version == version else { return nil }
        return e.value as? T
    }

    /// Keeps a model built elsewhere (unless a later one is there).
    public func store(_ key: String, _ value: Any, at stamp: ModelStamp) {
        lock.lock(); defer { lock.unlock() }
        if (entries[key]?.stamp).map({ $0 <= stamp }) ?? true { entries[key] = Entry(value: value, stamp: stamp) }
    }

    /// The keys a refresh at `stamp` would build: the kept ones, then `also`, that are not built
    /// for it yet. `first` come first.
    public func due(at stamp: ModelStamp, first: [String] = [], also: [String] = []) -> [String] {
        lock.lock(); defer { lock.unlock() }
        var order: [String] = []
        for k in first + kept + also where builders[k] != nil && !order.contains(k) {
            if let e = entries[k], e.stamp >= stamp { continue }
            order.append(k)
        }
        return order
    }

    /// Builds `keys` from `inputs` (call it off the main thread), keeping each unless a later one
    /// is there. Stops early when `cancelled` says so. The keys built.
    @discardableResult
    public func refresh(_ keys: [String], _ inputs: ModelInputs, cancelled: () -> Bool = { false }) -> [String] {
        var done: [String] = []
        for k in keys {
            if cancelled() { break }
            lock.lock()
            let b = builders[k], e = entries[k], fresh = (e?.stamp).map { $0 >= inputs.stamp } ?? false, free = clockFree.contains(k)
            lock.unlock()
            guard let b, !fresh else { continue }
            if free, let e, e.stamp.version == inputs.stamp.version, e.stamp.today == inputs.stamp.today, inputs.readings.reusedWindow {
                store(k, e.value, at: inputs.stamp)
                continue
            }
            let v = b(inputs)
            lock.lock()
            backgroundBuilds_ += 1
            if (entries[k]?.stamp).map({ $0 <= inputs.stamp }) ?? true { entries[k] = Entry(value: v, stamp: inputs.stamp) }
            lock.unlock()
            done.append(k)
        }
        return done
    }
}
