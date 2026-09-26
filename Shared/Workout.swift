import Foundation

struct WorkoutConfig: Codable, Equatable {
    var reps = 3
    var sets = 4
    var work = 30
    var restSet = 15
    var restRep = 60
    var prep = 10

    var normalized: Self {
        var c = self
        c.reps = min(99, max(1, reps))
        c.sets = min(99, max(1, sets))
        c.work = min(3599, max(1, work))
        c.restSet = min(3599, max(0, restSet))
        c.restRep = min(3599, max(0, restRep))
        c.prep = min(300, max(0, prep))
        return c
    }

    var phases: [WorkoutPhase] {
        let c = normalized
        var result: [WorkoutPhase] = []
        var cursor: TimeInterval = 0
        func append(_ title: String, _ seconds: Int, _ rep: Int, _ set: Int) {
            guard seconds > 0 else { return }
            result.append(WorkoutPhase(title: title, rep: rep, set: set,
                                       start: cursor, end: cursor + Double(seconds)))
            cursor += Double(seconds)
        }
        append("Chuẩn bị", c.prep, 1, 1)
        for rep in 1...c.reps {
            for set in 1...c.sets {
                append("Tập", c.work, rep, set)
                if set < c.sets { append("Nghỉ giữa hiệp", c.restSet, rep, set) }
            }
            if rep < c.reps { append("Nghỉ giữa rep", c.restRep, rep, c.sets) }
        }
        return result
    }
}

struct WorkoutPhase: Equatable {
    let title: String
    let rep: Int
    let set: Int
    let start: TimeInterval
    let end: TimeInterval
}

/// Chặn tiếng tích trùng khi timer chạy nhiều lần trong cùng một giây.
/// Khoá gồm phiên + mốc cuối pha + số giây nên pause/resume không kêu lại.
struct CountdownCueTracker {
    private var lastKey: String?

    mutating func shouldPlay(for session: WorkoutSession, at now: Date, enabled: Bool) -> Bool {
        guard enabled, session.startedAt != nil, let phase = session.phase(at: now) else { return false }
        let secondsLeft = Int(ceil(phase.end - session.elapsed(at: now)))
        guard (1...3).contains(secondsLeft) else { return false }
        let key = "\(session.id.uuidString):\(phase.end):\(secondsLeft)"
        guard key != lastKey else { return false }
        lastKey = key
        return true
    }
}

// Persist timestamps, never tick counts. A suspended process needs no execution
// time to recover the exact position when it resumes.
struct WorkoutSession: Codable, Equatable {
    let id: UUID
    let config: WorkoutConfig
    var accumulated: TimeInterval = 0
    var startedAt: Date?

    init(config: WorkoutConfig, now: Date) {
        id = UUID()
        self.config = config.normalized
        startedAt = now
    }

    var total: TimeInterval { config.phases.last?.end ?? 0 }
    func elapsed(at now: Date) -> TimeInterval {
        min(total, max(0, accumulated + (startedAt.map { max(0, now.timeIntervalSince($0)) } ?? 0)))
    }
    func remaining(at now: Date) -> TimeInterval { max(0, total - elapsed(at: now)) }
    func phase(at now: Date) -> WorkoutPhase? {
        let elapsed = elapsed(at: now)
        return config.phases.first { elapsed < $0.end }
    }
    func endDate(at now: Date) -> Date { now.addingTimeInterval(remaining(at: now)) }
    mutating func pause(at now: Date) {
        accumulated = elapsed(at: now)
        startedAt = nil
    }
    mutating func resume(at now: Date) {
        guard startedAt == nil, remaining(at: now) > 0 else { return }
        startedAt = now
    }
    mutating func skip(at now: Date) {
        guard let phase = phase(at: now) else { return }
        accumulated = phase.end
        if startedAt != nil { startedAt = now }
    }
}

func workoutTime(_ seconds: TimeInterval) -> String {
    let value = Int(ceil(max(0, seconds)))
    if value >= 3600 {
        return String(format: "%d:%02d:%02d", value / 3600, value / 60 % 60, value % 60)
    }
    return String(format: "%d:%02d", value / 60, value % 60)
}

/// Small, time-anchored payload. The system renders the countdown; the app
/// only publishes a new payload at a phase boundary or a user control action.
struct WorkoutPhaseDisplay: Codable, Hashable {
    let title: String
    let rep: Int
    let set: Int
    let reps: Int
    let sets: Int
    let start: Date
    let end: Date
    let pausedRemaining: TimeInterval?

    var position: String { "Rep \(rep)/\(reps) · Hiệp \(set)/\(sets)" }
    var compactPosition: String { "R\(rep) H\(set)" }
    var isRest: Bool { title.hasPrefix("Nghỉ") }
}

extension WorkoutSession {
    func phaseDisplay(at now: Date) -> WorkoutPhaseDisplay? {
        guard let phase = phase(at: now) else { return nil }
        let elapsed = elapsed(at: now)
        let anchor = now.addingTimeInterval(-elapsed)
        return WorkoutPhaseDisplay(title: phase.title, rep: phase.rep, set: phase.set,
            reps: config.reps, sets: config.sets,
            start: anchor.addingTimeInterval(phase.start),
            end: anchor.addingTimeInterval(phase.end),
            pausedRemaining: startedAt == nil ? phase.end - elapsed : nil)
    }

    func countdownCueOffsets(at now: Date) -> [TimeInterval] {
        guard let startedAt else { return [] }
        return config.phases.flatMap { phase -> [TimeInterval] in
            let duration = phase.end - phase.start
            let tickCount = min(3, max(1, Int(ceil(duration))))
            let phaseEnd = startedAt.addingTimeInterval(phase.end - accumulated)
            return (1...tickCount).reversed().compactMap { secondsLeft in
                let offset = phaseEnd.addingTimeInterval(-Double(secondsLeft)).timeIntervalSince(now)
                return offset >= 0.05 ? offset : nil
            }
        }
    }
}
