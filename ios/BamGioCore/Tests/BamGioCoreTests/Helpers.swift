import Testing
@testable import BamGioCore

/// Đồng hồ giả để tua thời gian. Tiêm vào engine qua `Engine(now:)`.
@MainActor
final class FakeClock {
    private var t: Int
    init(start: Int = 1_700_000_000_000) { self.t = start }
    var now: () -> Int { { [self] in t } }
    @discardableResult
    func advance(_ ms: Int) -> Int {
        t += ms
        return t
    }
}

/// Ghi lại mọi sự kiện engine bắn ra, để test khẳng định "bíp đúng mấy lần".
@MainActor
final class EventLog {
    var phase: [Int] = []
    var countdown: [Int] = []
    var done = 0
    var change = 0
    private var sub: Subscription?

    init(_ engine: Engine) {
        sub = engine.subscribe { [weak self] event in
            guard let self else { return }
            switch event {
            case .phase(_, let index): phase.append(index)
            case .countdown(let secondsLeft, _, _): countdown.append(secondsLeft)
            case .done: done += 1
            case .change: change += 1
            }
        }
    }

    func stop() { sub?.cancel() }
}

/// Chạy vòng lặp vẽ giả: tua `totalMs` bằng những bước `step` và sync mỗi bước,
/// đúng như Timer(TICK) làm trên máy thật.
@MainActor
func runFor(_ engine: Engine, _ clock: FakeClock, _ totalMs: Int, step: Int = 100) {
    var elapsed = 0
    while elapsed < totalMs {
        clock.advance(step)
        engine.sync()
        elapsed += step
    }
}
