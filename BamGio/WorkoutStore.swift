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
            audioRefreshTask?.cancel()
            audioRefreshTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(200))
                guard !Task.isCancelled else { return }
                self?.refreshCountdownAudio()
            }
        }
    }
    /// Giữ màn hình sáng khi buổi tập đang chạy và app ở trên cùng (PWA "giữ sáng").
    /// iOS chỉ cho tắt khoá tự động khi app đang mở; ở nền máy vẫn khoá theo cài đặt.
    @Published var keepScreenAwake: Bool {
        didSet {
            defaults.set(keepScreenAwake, forKey: "native.keepScreenAwake.v1")
            updateIdleTimer()
        }
    }
    /// Tắt thì phiên HealthKit vẫn chạy để giữ app chạy nền, nhưng kết thúc bằng
    /// discard nên không ghi gì vào Sức khoẻ. Đọc lúc kết thúc buổi tập.
    @Published var saveToHealth: Bool {
        didSet { defaults.set(saveToHealth, forKey: "native.saveToHealth.v1") }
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
    private var audioRetryTask: Task<Void, Never>?
    private var restored = false
    /// Theo scenePhase, không theo `applicationState` (có thể còn `.inactive` lúc chuyển).
    private var isForeground = false

    #if DEBUG
    /// Hook cho BamGioUITests (`-uiTesting`): đọc kết quả mà UI không hiện ra.
    static let isUITesting = ProcessInfo.processInfo.arguments.contains("-uiTesting")
    @Published private(set) var debugIdleTimerDisabled = false
    /// Số lần gửi Live Activity khi app ở nền: chỉ tăng nếu iOS còn cho app chạy.
    @Published private(set) var debugBackgroundPublishes = 0
    @Published private(set) var debugAudioRestarts = 0
    #endif

    /// Buổi tập có được lưu vào Sức khoẻ không. Test UI không ghi buổi tập rác.
    var shouldSaveWorkout: Bool {
        #if DEBUG
        if Self.isUITesting { return false }
        #endif
        return saveToHealth
    }

    #if DEBUG
    /// Test UI chạy trên iPhone thật của người dùng: kho riêng để không đụng cài đặt/
    /// phiên thật; `-uiTestReset` xoá cả kho đó.
    static func uiTestDefaults() -> UserDefaults {
        let suite = "com.doquan.bamgio.native.uiTesting"
        let defaults = UserDefaults(suiteName: suite)!
        if ProcessInfo.processInfo.arguments.contains("-uiTestReset") {
            defaults.removePersistentDomain(forName: suite)
        }
        return defaults
    }
    #endif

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
        keepScreenAwake = defaults.object(forKey: "native.keepScreenAwake.v1") as? Bool ?? true
        saveToHealth = defaults.object(forKey: "native.saveToHealth.v1") as? Bool ?? true
        session = defaults.data(forKey: "native.session.v1")
            .flatMap { try? JSONDecoder().decode(WorkoutSession.self, from: $0) }
        countdownAudio.onNeedsRestart = { [weak self] in
            #if DEBUG
            self?.debugAudioRestarts += 1
            #endif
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
                let recovered = try await recoverHealthSession()
                if recovered, let session, session.remaining(at: Date()) > 0 {
                    if session.startedAt == nil { health.pause() }
                    else { health.resume() }
                    healthMessage = nil
                } else if recovered, let finished = session?.finishDate {
                    // Hết giờ khi app không chạy: lưu/huỷ theo công tắc, kết thúc đúng lúc hết giờ.
                    healthMessage = nil
                    await finishHealthWorkout(at: finished, completed: true)
                } else if recovered {
                    // Phiên không còn buổi tập đã lưu đi kèm: huỷ.
                    try await health.finish(at: Date(), save: false)
                    healthMessage = nil
                } else if session?.startedAt != nil, (session?.remaining(at: Date()) ?? 0) > 0 {
                    self.session?.pause(at: Date())
                    healthMessage = "Tap Resume to restart background tracking for your saved workout."
                }
            } catch {
                // Buổi tập đã hết giờ thì không tạm dừng, để lần khôi phục sau còn `finishDate`.
                if (session?.remaining(at: Date()) ?? 0) > 0 { session?.pause(at: Date()) }
                healthMessage = "Couldn’t restore the background workout: \(error.localizedDescription)"
            }
            updating = false
        }
        await synchronize()
    }

    /// Test UI không nhận (rồi huỷ) phiên HealthKit của buổi tập thật đang chạy.
    private func recoverHealthSession() async throws -> Bool {
        #if DEBUG
        if Self.isUITesting { return false }
        #endif
        return try await health.recover()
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

    /// Kết thúc buổi tập. Bấm Kết thúc giữa buổi thì người dùng chọn có lưu vào Sức khỏe
    /// không (chỉ khi bật "Save to Health"). Sau khi hoàn thành, `synchronize()` thường đã
    /// lưu và đóng phiên HealthKit; Go Again/Settings truyền `true` để vẫn lưu nếu lần đó
    /// chưa chạy xong.
    func reset(saveToHealth save: Bool) async {
        guard !updating else { return }
        updating = true
        audioRefreshTask?.cancel()
        countdownAudio.stop()
        await finishHealthWorkout(at: Date(), completed: false, save: save)
        session = nil
        updating = false
        await synchronize()
    }

    /// Kết thúc phiên HealthKit: lưu khi `save` và `shouldSaveWorkout`, ngược lại huỷ.
    /// `completed` (hết giờ, khác bấm Kết thúc) chỉ đổi lời báo lỗi.
    private func finishHealthWorkout(at date: Date, completed: Bool, save: Bool = true) async {
        let saving = save && shouldSaveWorkout
        do { try await health.finish(at: date, save: saving) }
        catch {
            let reason = error.localizedDescription
            healthMessage = !saving ? "Couldn’t end the background workout: \(reason)"
                : completed ? "Workout finished but couldn’t be saved to Health: \(reason)"
                : "Couldn’t save the workout: \(reason)"
        }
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

    /// Gọi khi scene đổi trạng thái. Ra nền: đảm bảo audio giữ app chạy vẫn phát
    /// trước khi iOS treo app, vì chỉ app đang chạy mới đổi pha được trên Island.
    func scenePhaseChanged(to phase: ScenePhase) async {
        isForeground = phase == .active
        updateIdleTimer()
        switch phase {
        case .active:
            await restore()
        case .background:
            guard let session, session.startedAt != nil, session.remaining(at: Date()) > 0 else { return }
            let task = UIApplication.shared.beginBackgroundTask(withName: "BamGio.sync")
            if !countdownAudio.isRunning { refreshCountdownAudio() }
            await synchronize()
            UIApplication.shared.endBackgroundTask(task)
        default:
            break
        }
    }

    private func updateIdleTimer() {
        let running = session?.startedAt != nil && (session?.remaining(at: Date()) ?? 0) > 0
        let disabled = keepScreenAwake && running && isForeground
        if UIApplication.shared.isIdleTimerDisabled != disabled {
            UIApplication.shared.isIdleTimerDisabled = disabled
        }
        #if DEBUG
        debugIdleTimerDisabled = UIApplication.shared.isIdleTimerDisabled
        #endif
    }

    private func refreshCountdownAudio(at now: Date = Date()) {
        audioRetryTask?.cancel()
        guard let session, session.startedAt != nil, session.remaining(at: now) > 0 else {
            countdownAudio.stop()
            return
        }
        let scheduled = countdownAudio.schedule(
            offsets: session.countdownCueOffsets(at: now), volume: countdownTickVolume)
        audioMessage = scheduled ? nil : "Couldn’t start background audio. The Live Activity may pause until you reopen the app."
        guard !scheduled else { return }
        // Thường do đang bị ngắt (cuộc gọi). Thử lại định kỳ thay vì đợi lần đổi
        // pha sau, vì không có audio thì app sẽ bị treo ở nền.
        audioRetryTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            self?.refreshCountdownAudio()
        }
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
        defer { updating = false; configureTimer(); updateIdleTimer() }
        let now = Date()
        persist()
        lastPublishedPhase = session?.phase(at: now)
        if let session, session.remaining(at: now) <= 0 {
            countdownAudio.stop()
            // App có thể bị treo qua lúc hết giờ: kết thúc đúng lúc hết giờ, không phải lúc mở lại.
            await finishHealthWorkout(at: session.finishDate ?? now, completed: true)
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
        #if DEBUG
        if background { debugBackgroundPublishes += 1 }
        #endif
        if let activity = Activity<WorkoutAttributes>.activities.first(where: { $0.attributes.sessionID == session.id }) {
            await activity.update(content)
            return
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            activityMessage = "Live Activities are off. Turn them on for Bấm Giờ in Settings."
            return
        }
        guard session.remaining(at: now) <= 8 * 3600 else {
            activityMessage = "This workout is longer than the 8-hour Live Activity limit. The in-app timer still works."
            return
        }
        do {
            let attributes = WorkoutAttributes(sessionID: session.id,
                structure: "\(session.config.reps) reps · \(session.config.sets) sets × \(session.config.work)s")
            _ = try Activity.request(attributes: attributes, content: content, pushType: nil)
            activityMessage = nil
        } catch {
            activityMessage = "Couldn’t start the Live Activity: \(error.localizedDescription)"
        }
    }
}
