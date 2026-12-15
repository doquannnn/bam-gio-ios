import AppIntents

/// Siri/Phím tắt: thiết lập buổi tập theo câu nói rồi bắt đầu ngay.
///
/// Hai đường vào, gộp lại (tham số rời thắng phần đọc từ câu):
/// - Siri AI/Phím tắt điền tham số rời (`sets`, `repsPerSet`…).
/// - Siri thường không điền được số từ câu nói vào App Shortcut, nên khi không có
///   tham số nào, intent hỏi "Describe the workout" và đọc câu trả lời bằng
///   `SpokenWorkout(parsing:)`.
/// Phần không nói giữ cấu hình đã lưu. Mở app lên trước vì bắt đầu phiên HealthKit,
/// âm thanh nền và Live Activity đáng tin nhất khi app ở trên cùng.
struct StartWorkoutIntent: AppIntent {
    static let title: LocalizedStringResource = "Start Workout"
    static let description = IntentDescription(
        "Sets up the timer from what you say, then starts the workout right away.")
    static let supportedModes: IntentModes = .foreground(.immediate)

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
        // Mở nguội từ Siri: chờ bước khôi phục phiên lúc launch xong, nếu không
        // `start()` thấy `updating` và lặng lẽ bỏ qua.
        await store.restore()
        var waited = 0
        while store.updating, waited < 50 {
            try await Task.sleep(for: .milliseconds(100))
            waited += 1
        }
        guard store.session == nil else { throw StartWorkoutError.alreadyRunning }

        let explicit = SpokenWorkout(sets: sets, repsPerSet: repsPerSet, secondsPerRep: secondsPerRep,
                                     restBetweenSets: restBetweenSets, restBetweenReps: restBetweenReps,
                                     getReady: getReady)
        var request = (plan.map(SpokenWorkout.init(parsing:)) ?? SpokenWorkout()).merging(explicit)
        if request.isEmpty, plan == nil {
            let text = try await $plan.requestValue(
                "Describe the workout. For example: 3 sets of 6 reps, 30 seconds each, 10 seconds rest between sets.")
            request = SpokenWorkout(parsing: text)
        }
        guard !request.isEmpty else { throw StartWorkoutError.notUnderstood }

        store.config = request.applied(to: store.config)
        await store.start()
        guard store.session != nil else {
            throw StartWorkoutError.couldNotStart(store.healthMessage ?? "Open Bấm Giờ to check what went wrong.")
        }
        return .result(dialog: "Starting \(store.config.spokenSummary)")
    }
}

enum StartWorkoutError: Error, CustomLocalizedStringResourceConvertible {
    case alreadyRunning
    case notUnderstood
    case couldNotStart(String)

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .alreadyRunning:
            "A workout is already running. End it in Bấm Giờ before starting a new one."
        case .notUnderstood:
            "I couldn’t find the workout numbers. Try: 3 sets of 6 reps, 30 seconds each, 10 seconds rest between sets."
        case .couldNotStart(let reason):
            "Couldn’t start the workout. \(reason)"
        }
    }
}

/// Câu gọi Siri không cần cài đặt. Bản tiếng Việt nằm trong `AppShortcuts.xcstrings`.
struct BamGioShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: StartWorkoutIntent(),
                    phrases: [
                        "Start a workout in \(.applicationName)",
                        "Set up a workout in \(.applicationName)",
                        "Start \(.applicationName)",
                    ],
                    shortTitle: "Start Workout",
                    systemImageName: "timer")
    }
}
