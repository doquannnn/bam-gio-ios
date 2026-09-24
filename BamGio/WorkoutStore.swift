import ActivityKit
import SwiftUI

@MainActor
final class WorkoutStore: ObservableObject {
    @Published var config: WorkoutConfig {
        didSet { save(config, key: "native.config.v1") }
    }
    @Published private(set) var session: WorkoutSession?
    @Published var activityMessage: String?
    @Published private(set) var updating = false
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        config = defaults.data(forKey: "native.config.v1")
            .flatMap { try? JSONDecoder().decode(WorkoutConfig.self, from: $0) }?.normalized ?? WorkoutConfig()
        session = defaults.data(forKey: "native.session.v1")
            .flatMap { try? JSONDecoder().decode(WorkoutSession.self, from: $0) }
    }

    private func save<T: Encodable>(_ value: T, key: String) {
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: key) }
    }

    func start() async {
        guard !updating else { return }
        session = WorkoutSession(config: config, now: Date())
        await synchronize()
    }
    func togglePause() async {
        guard !updating, var current = session else { return }
        if current.startedAt == nil { current.resume(at: Date()) }
        else { current.pause(at: Date()) }
        session = current
        await synchronize()
    }
    func skip() async {
        guard !updating, var current = session else { return }
        current.skip(at: Date())
        session = current
        await synchronize()
    }
    func reset() async {
        guard !updating else { return }
        session = nil
        await synchronize()
    }

    // Called only on controls, foreground entry and completion, never every tick.
    func synchronize() async {
        guard !updating else { return }
        updating = true
        defer { updating = false }
        let now = Date()
        if let session { save(session, key: "native.session.v1") }
        else { defaults.removeObject(forKey: "native.session.v1") }

        for activity in Activity<WorkoutAttributes>.activities {
            if activity.attributes.sessionID != session?.id || (session?.remaining(at: now) ?? 0) <= 0 {
                var final = activity.content.state
                final.finished = true
                await activity.end(ActivityContent(state: final, staleDate: nil), dismissalPolicy: .immediate)
            }
        }
        guard let session, session.remaining(at: now) > 0 else { return }
        let state = WorkoutAttributes.ContentState(
            start: now.addingTimeInterval(-session.elapsed(at: now)),
            end: session.endDate(at: now),
            pausedRemaining: session.startedAt == nil ? session.remaining(at: now) : nil,
            finished: false)
        let content = ActivityContent(state: state, staleDate: session.startedAt == nil ? nil : state.end)
        if let activity = Activity<WorkoutAttributes>.activities.first(where: { $0.attributes.sessionID == session.id }) {
            await activity.update(content)
            return
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            activityMessage = "Live Activity đang tắt. Bật Hoạt động trực tiếp cho Bấm Giờ trong Cài đặt."
            return
        }
        guard session.remaining(at: now) <= 8 * 3600 else {
            activityMessage = "Buổi tập dài hơn giới hạn 8 giờ của Live Activity. Bộ đếm trong app vẫn hoạt động."
            return
        }
        do {
            let attributes = WorkoutAttributes(sessionID: session.id,
                structure: "\(session.config.reps) rep · \(session.config.sets) hiệp × \(session.config.work)s")
            _ = try Activity.request(attributes: attributes, content: content, pushType: nil)
            activityMessage = nil
        } catch {
            activityMessage = "Không thể mở Live Activity: \(error.localizedDescription)"
        }
    }
}
