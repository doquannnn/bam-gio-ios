import ActivityKit
import SwiftUI
import HealthKit
import os

/// Log chẩn đoán chạy nền. Xem trên Mac: Console.app → chọn iPhone →
/// lọc subsystem `com.doquan.bamgio.native`.
enum Log {
    static let audio = Logger(subsystem: "com.doquan.bamgio.native", category: "audio")
    static let activity = Logger(subsystem: "com.doquan.bamgio.native", category: "activity")
    static let health = Logger(subsystem: "com.doquan.bamgio.native", category: "health")
    static let app = Logger(subsystem: "com.doquan.bamgio.native", category: "app")
}

@MainActor
final class WorkoutStore: ObservableObject {
    @Published var config: WorkoutConfig {
        didSet { save(config, key: "native.config.v1") }
    }
    @Published var countdownTickVolume: Float {
        didSet {
            defaults.set(countdownTickVolume, forKey: "native.countdownTickVolume.v1")
            if countdownTickVolume == 0 {
                countdownAudio.stop()
            }
            audioRefreshTask?.cancel()
            audioRefreshTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(200))
                guard !Task.isCancelled else { return }
                self?.refreshCountdownAudio()
            }
        }
    }
    @Published private(set) var session: WorkoutSession?
    @Published var activityMessage: String?
    @Published var healthMessage: String?
    @Published var audioMessage: String?
    @Published private(set) var updating = false
    private let defaults: UserDefaults
    private let health = HealthWorkout()
    private let countdownAudio = CountdownAudio()
    private var timer: Timer?
    private var lastPublishedPhase: WorkoutPhase?
    /// Một lần đồng bộ bị bỏ qua vì đang `updating` (vd. khôi phục âm thanh trùng
    /// lúc mở app); Timer chạy lại ngay thay vì đợi tới lần đổi pha sau.
    private var needsResync = false
    private var audioRefreshTask: Task<Void, Never>?
    private var restored = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        config = defaults.data(forKey: "native.config.v1")
            .flatMap { try? JSONDecoder().decode(WorkoutConfig.self, from: $0) }?.normalized ?? WorkoutConfig()
        if defaults.object(forKey: "native.countdownTickVolume.v1") != nil {
            countdownTickVolume = defaults.float(forKey: "native.countdownTickVolume.v1")
        } else {
            // Giữ lựa chọn bật/tắt của bản cũ khi nâng cấp; từ đây chỉ dùng volume.
            countdownTickVolume = defaults.object(forKey: "native.countdownTicks.v1") == nil ||
                defaults.bool(forKey: "native.countdownTicks.v1") ? 0.45 : 0
        }
        session = defaults.data(forKey: "native.session.v1")
            .flatMap { try? JSONDecoder().decode(WorkoutSession.self, from: $0) }
        countdownAudio.onNeedsRestart = { [weak self] in
            // Có thể đã qua ranh giới pha khi app không chạy: đồng bộ cả Live Activity.
            Task { await self?.synchronize() }
        }
        health.onFailure = { [weak self] message in
            guard let self else { return }
            Log.health.error("\(message, privacy: .public)")
            self.healthMessage = message
            self.session?.pause(at: Date())
            self.countdownAudio.stop()
            Task { await self.synchronize() }
        }
    }

    private func save<T: Encodable>(_ value: T, key: String) {
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: key) }
    }

    private func persist() {
        if let session { save(session, key: "native.session.v1") }
        else { defaults.removeObject(forKey: "native.session.v1") }
    }

    func restore() async {
        guard !updating else { return }
        if !restored {
            restored = true
            updating = true
            do {
                let recovered = try await health.recover()
                if recovered, let session, session.remaining(at: Date()) > 0 {
                    if session.startedAt == nil { health.pause() }
                    else { health.resume() }
                    healthMessage = nil
                } else if recovered {
                    try await health.finish(at: Date(), save: false)
                    healthMessage = nil
                } else if session?.startedAt != nil, (session?.remaining(at: Date()) ?? 0) > 0 {
                    self.session?.pause(at: Date())
                    healthMessage = "Bấm Tiếp tục để khởi động phiên tập nền cho buổi tập đang lưu."
                }
            } catch {
                session?.pause(at: Date())
                healthMessage = "Không khôi phục được phiên tập nền: \(error.localizedDescription)"
            }
            updating = false
        }
        await synchronize()
    }

    func start() async {
        guard !updating, session == nil else { return }
        updating = true
        do {
            try await health.authorize()
            let now = Date()
            session = WorkoutSession(config: config, now: now)
            persist()
            try await health.begin(at: now)
            healthMessage = nil
        } catch {
            session = nil
            persist()
            healthMessage = error.localizedDescription
        }
        updating = false
        await synchronize()
    }

    func togglePause() async {
        guard !updating, var current = session, current.remaining(at: Date()) > 0 else { return }
        updating = true
        if current.startedAt == nil {
            do {
                if health.active == nil {
                    try await health.authorize()
                    try await health.begin(at: Date())
                } else { health.resume() }
                current.resume(at: Date())
                healthMessage = nil
            } catch { healthMessage = error.localizedDescription }
        } else {
            current.pause(at: Date())
            health.pause()
            countdownAudio.stop()
        }
        session = current
        updating = false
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
        updating = true
        audioRefreshTask?.cancel()
        countdownAudio.stop()
        do { try await health.finish(at: Date(), save: true) }
        catch { healthMessage = "Không lưu được buổi tập: \(error.localizedDescription)" }
        session = nil
        updating = false
        await synchronize()
    }

    private func configureTimer() {
        let shouldRun = session?.startedAt != nil && (session?.remaining(at: Date()) ?? 0) > 0
        guard shouldRun else {
            timer?.invalidate()
            timer = nil
            return
        }
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, !self.updating, let session = self.session else { return }
                let now = Date()
                if self.needsResync || session.phase(at: now) != self.lastPublishedPhase
                    || session.remaining(at: now) <= 0 {
                    await self.synchronize()
                }
            }
        }
        timer?.tolerance = 0.1
    }

    private func refreshCountdownAudio(at now: Date = Date()) {
        guard let session, session.startedAt != nil, session.remaining(at: now) > 0 else {
            countdownAudio.stop()
            return
        }
        let scheduled = countdownAudio.schedule(
            offsets: session.countdownCueOffsets(at: now), volume: countdownTickVolume)
        audioMessage = scheduled ? nil : "Không khởi động được âm thanh nền."
    }

    // System-rendered countdown handles seconds. Publish only at phase changes,
    // foreground reconciliation, and explicit controls.
    func synchronize() async {
        guard !updating else {
            needsResync = true
            return
        }
        needsResync = false
        updating = true
        defer { updating = false; configureTimer() }
        let now = Date()
        persist()
        lastPublishedPhase = session?.phase(at: now)
        if let session, session.remaining(at: now) <= 0 {
            countdownAudio.stop()
            do { try await health.finish(at: now, save: true) }
            catch { healthMessage = "Buổi tập đã xong nhưng chưa lưu được vào Sức khoẻ: \(error.localizedDescription)" }
        }
        for activity in Activity<WorkoutAttributes>.activities {
            if activity.attributes.sessionID != session?.id || (session?.remaining(at: now) ?? 0) <= 0 {
                var final = activity.content.state
                final.finished = true
                await activity.end(ActivityContent(state: final, staleDate: nil), dismissalPolicy: .immediate)
            }
        }
        guard let session, session.remaining(at: now) > 0 else { return }
        refreshCountdownAudio(at: now)
        let state = WorkoutAttributes.ContentState(
            start: now.addingTimeInterval(-session.elapsed(at: now)),
            end: session.endDate(at: now),
            pausedRemaining: session.startedAt == nil ? session.remaining(at: now) : nil,
            finished: false, phase: session.phaseDisplay(at: now))
        // Lùi 2 giây để độ trễ Timer/ActivityKit ở ranh giới pha không làm Island
        // nháy trạng thái "Mở app để cập nhật"; app bị treo thật vẫn bị đánh dấu.
        let content = ActivityContent(state: state,
            staleDate: session.startedAt == nil ? nil : state.phase?.end.addingTimeInterval(2))
        let label = state.phase.map { "\($0.compactPosition) \($0.title)" } ?? "-"
        let background = UIApplication.shared.applicationState == .background
        Log.activity.notice("Publish \(label, privacy: .public) paused=\(state.pausedRemaining != nil) bg=\(background)")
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
