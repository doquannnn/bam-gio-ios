import AppIntents

/// Siri/Phím tắt: thiết lập buổi tập theo câu nói rồi bắt đầu ngay.
///
/// Hai đường vào, gộp lại (tham số rời thắng phần đọc từ câu):
/// - Siri AI/Phím tắt điền tham số rời (`sets`, `repsPerSet`…).
/// - Siri thường không điền được số từ câu nói vào App Shortcut, nên khi không có
///   tham số nào, intent hỏi một câu mô tả và đọc bằng `SpokenWorkout(parsing:)`.
///   Số đếm/thời lượng chính nào còn thiếu thì hỏi từng số một.
/// Phần không nói giữ cấu hình đã lưu. Hỏi đáp chạy ở nền trong giao diện Siri
/// (`.deferred`); chỉ khi đủ số mới mở app, vì bắt đầu phiên HealthKit, âm thanh nền
/// và Live Activity đáng tin nhất khi app ở trên cùng. Bản đầu mở app ngay
/// (`.immediate`) thì trên iPhone thật Siri hỏi được nhưng câu trả lời không tới.
struct StartWorkoutIntent: AppIntent {
    static let title: LocalizedStringResource = "Start Intervals"
    static let description = IntentDescription(
        "Sets up the timer from what you say, then starts the workout right away.")
    static let supportedModes: IntentModes = .foreground(.deferred)

    @Parameter(title: "Workout",
               description: "For example: 3 sets of 6 reps, 30 seconds each, 10 seconds rest between sets.")
    var plan: String?

    @Parameter(title: "Sets", description: "How many sets (rounds).", inclusiveRange: (1, 99))
    var sets: Int?

    @Parameter(title: "Reps per Set", description: "Work intervals in one set.", inclusiveRange: (1, 99))
    var repsPerSet: Int?

    @Parameter(title: "Seconds per Rep", inclusiveRange: (1, 3599))
    var secondsPerRep: Int?

    @Parameter(title: "Rest Between Sets (seconds)", inclusiveRange: (0, 3599))
    var restBetweenSets: Int?

    @Parameter(title: "Rest Between Reps (seconds)", inclusiveRange: (0, 3599))
    var restBetweenReps: Int?

    @Parameter(title: "Get Ready (seconds)", inclusiveRange: (0, 300))
    var getReady: Int?

    static var parameterSummary: some ParameterSummary {
        Summary("Start \(\.$plan)") {
            \.$sets
            \.$repsPerSet
            \.$secondsPerRep
            \.$restBetweenSets
            \.$restBetweenReps
            \.$getReady
        }
    }

    @Dependency private var store: WorkoutStore

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        // Phiên đã lưu đọc từ UserDefaults ngay lúc tạo store: từ chối trước khi hỏi gì.
        guard store.session == nil else { throw StartWorkoutError.alreadyRunning }

        let explicit = SpokenWorkout(sets: sets, repsPerSet: repsPerSet, secondsPerRep: secondsPerRep,
                                     restBetweenSets: restBetweenSets, restBetweenReps: restBetweenReps,
                                     getReady: getReady)
        var request = SpokenWorkout()
        if let plan {
            request = SpokenWorkout(parsing: plan)
            Log.app.info("Siri workout plan: \(plan, privacy: .public)")
        }
        request = request.merging(explicit)
        if request.isEmpty, plan == nil {
            let text = try await $plan.requestValue(
                "How should I set up the workout? For example: 3 sets of 6 reps, 30 seconds each, 10 seconds rest between sets.")
            Log.app.info("Siri workout reply: \(text, privacy: .public)")
            request = SpokenWorkout(parsing: text)
        }
        // Siri nhận một con số rời đáng tin hơn một câu dài: hỏi từng số chính còn thiếu.
        if request.sets == nil {
            request.sets = try await $sets.requestValue("How many sets?")
        }
        if request.repsPerSet == nil {
            request.repsPerSet = try await $repsPerSet.requestValue("How many reps in each set?")
        }
        if request.secondsPerRep == nil {
            request.secondsPerRep = try await $secondsPerRep.requestValue("How many seconds is each rep?")
        }
        Log.app.info("Siri workout request: \(String(describing: request), privacy: .public)")

        try await continueInForeground(alwaysConfirm: false)
        // Mở nguội từ Siri: chờ bước khôi phục phiên lúc launch xong, nếu không
        // `start()` thấy `updating` và lặng lẽ bỏ qua.
        await store.restore()
        var waited = 0
        while store.updating, waited < 50 {
            try await Task.sleep(for: .milliseconds(100))
            waited += 1
        }
        guard store.session == nil else { throw StartWorkoutError.alreadyRunning }

        store.config = request.applied(to: store.config)
        await store.start()
        guard store.session != nil else {
            Log.app.error("Siri workout did not start: \(store.healthMessage ?? "no message", privacy: .public)")
            throw StartWorkoutError.couldNotStart(store.healthMessage ?? "Open Bấm Giờ to check what went wrong.")
        }
        return .result(dialog: "Starting \(store.config.spokenSummary)")
    }
}

enum StartWorkoutError: Error, CustomLocalizedStringResourceConvertible {
    case alreadyRunning
    case couldNotStart(String)

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .alreadyRunning:
            "A workout is already running. End it in Bấm Giờ before starting a new one."
        case .couldNotStart(let reason):
            "Couldn’t start the workout. \(reason)"
        }
    }
}

/// Câu gọi Siri không cần cài đặt. Bản tiếng Việt nằm trong `AppShortcuts.xcstrings`.
/// Không dùng "workout"/"buổi tập" hay "timer" trong câu gọi: Siri dành các từ đó cho
/// miền tập luyện và đồng hồ của hệ thống. Bản đầu dùng "Start a workout in …" thì
/// Siri chuyển thẳng sang app Fitness (log: "SiriKit Background Workout"), không gọi intent.
struct BamGioShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: StartWorkoutIntent(),
                    phrases: [
                        "Start intervals in \(.applicationName)",
                        "Set up intervals in \(.applicationName)",
                        "Start training in \(.applicationName)",
                        "\(.applicationName) intervals",
                    ],
                    shortTitle: "Start Intervals",
                    systemImageName: "timer")
    }
}
