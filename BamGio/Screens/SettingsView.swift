import SwiftUI

/// Màn hình Cài đặt. Chỉ đọc giá trị và gọi callback; ContentView nối với WorkoutStore.
struct SettingsView: View {
    @Binding var config: WorkoutConfig
    @Binding var tickVolume: Float
    @Binding var keepScreenAwake: Bool
    @Binding var saveToHealth: Bool
    var notices: [WorkoutNotice] = []
    var isBusy = false
    let onStart: () -> Void

    @FocusState private var focusedField: SettingField?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        ScrollView {
            BamScreenContent {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    metrics
                    countGroup
                    timeGroup
                    deviceGroup
                    structureGroup
                    footerNotes
                }
                .padding(.top, BamSpace.s6)
                .padding(.bottom, BamSpace.s6)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .background(BamColor.background.ignoresSafeArea())
        .safeAreaBar(edge: .bottom) {
            BamScreenContent {
                Button {
                    focusedField = nil
                    onStart()
                } label: {
                    Label("Start", systemImage: "play.fill")
                }
                .buttonStyle(BamPillButtonStyle())
                .disabled(isBusy)
            }
            // Không nền đặc: nút kính nổi trên nội dung, hệ thống tự làm mờ mép cuộn.
            .padding(.vertical, BamSpace.s4)
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { focusedField = nil }
            }
        }
    }

    // MARK: Nội dung

    private var header: some View {
        HStack(alignment: .center, spacing: BamSpace.s3) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Workout Timer")
                    .bamFont(.title)
                    .foregroundStyle(BamColor.text)
                    .accessibilityAddTraits(.isHeader)
                Text("One workout, at your own pace.")
                    .bamFont(.small)
                    .foregroundStyle(BamColor.textSecondary)
            }
            Spacer(minLength: 0)
            TickMuteButton(volume: $tickVolume)
        }
        .padding(.bottom, BamSpace.s6)
    }

    private var metrics: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: BamSpace.s3))
            : AnyLayout(HStackLayout(spacing: BamSpace.s3))
        return layout {
            BamMetricCard(title: "Total time", value: workoutTime(config.phases.last?.end ?? 0),
                          tint: BamColor.link)
            BamMetricCard(title: "Total sets", value: config.totalSets == 1 ? "1 set" : "\(config.totalSets) sets",
                          font: .metricCompact, tint: WorkoutPhaseKind.restRep.colors.main)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.bottom, BamSpace.s1)
    }

    private var countGroup: some View {
        BamGroup(title: "Count") {
            stepperRow(.reps)
            stepperRow(.sets)
        }
    }

    private var timeGroup: some View {
        BamGroup(title: "Time", note: "In seconds · +/− changes by 5 seconds") {
            stepperRow(.work)
            stepperRow(.restSet)
            stepperRow(.restRep)
            stepperRow(.prep)
        }
    }

    private var deviceGroup: some View {
        BamGroup(title: "Device") {
            TickVolumeRow(volume: $tickVolume)
            // `#wakeToggle` của PWA: chỉ có hiệu lực khi app đang mở; ở Home hoặc app
            // khác, máy khoá theo cài đặt Khoá tự động.
            toggleRow("Keep screen on", hint: "While a workout runs with the app open",
                      label: "Keep screen on during workouts", isOn: $keepScreenAwake)
            // Tắt vẫn xin quyền ghi Workouts: phiên HealthKit giữ app chạy nền khi khoá máy.
            toggleRow("Save to Health",
                      hint: saveToHealth ? "Saves each workout; only asks to write Workouts."
                                         : "Not saved. Still asks to write Workouts so tracking works while locked.",
                      label: "Save workouts to Health", isOn: $saveToHealth)
        }
    }

    private var structureGroup: some View {
        BamGroup(title: "Workout structure") {
            VStack(alignment: .leading, spacing: 14) {
                BamPhaseTimeline(phases: config.phases)
                BamPhaseLegend()
                Text(config.structureDescription)
                    .bamFont(.caption)
                    .lineSpacing(3)
                    .foregroundStyle(BamColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, BamSpace.s4)
        }
    }

    private var footerNotes: some View {
        VStack(alignment: .leading, spacing: BamSpace.s3) {
            ForEach(notices) { BamNotice(message: $0.message, systemImage: $0.systemImage) }
            Label("Follow reps, sets and phase time right on the Lock Screen and Dynamic Island.", systemImage: "lock.iphone")
                .bamFont(.small)
                .foregroundStyle(BamColor.textSecondary)
        }
        .padding(.top, BamSpace.s6)
    }

    private func toggleRow(_ title: String, hint: String, label: String, isOn: Binding<Bool>) -> some View {
        BamFieldRow(title: title, hint: hint) {
            Toggle(label, isOn: isOn)
                .labelsHidden()
                .tint(BamColor.action)
                .frame(minWidth: BamLayout.minTarget, minHeight: BamLayout.minTarget)
        }
    }

    private func stepperRow(_ field: SettingField) -> some View {
        BamFieldRow(title: field.title, hint: field.hint) {
            BamNumberStepper(
                title: field.title,
                value: $config[dynamicMember: field.keyPath],
                range: field.range,
                step: field.step,
                field: field,
                focus: $focusedField
            )
        }
    }
}

/// Các ô số của màn hình cài đặt, cùng nhãn/giới hạn với `FIELDS` + `LIMITS` của PWA.
enum SettingField: CaseIterable, Hashable {
    case reps, sets, work, restSet, restRep, prep

    var title: String {
        switch self {
        case .reps: "Reps"
        case .sets: "Sets per rep"
        case .work: "Work per set"
        case .restSet: "Rest between sets"
        case .restRep: "Rest between reps"
        case .prep: "Get ready"
        }
    }

    var hint: String {
        switch self {
        case .reps: "Each rep contains several sets"
        case .sets: "Work intervals in one rep"
        case .work: "Seconds of work in one set"
        case .restSet: "Within the same rep"
        case .restRep: "After all sets of a rep"
        case .prep: "Countdown before the first set"
        }
    }

    var keyPath: WritableKeyPath<WorkoutConfig, Int> {
        switch self {
        case .reps: \.reps
        case .sets: \.sets
        case .work: \.work
        case .restSet: \.restSet
        case .restRep: \.restRep
        case .prep: \.prep
        }
    }

    var range: ClosedRange<Int> {
        switch self {
        case .reps, .sets: 1...99
        case .work: 1...3599
        case .restSet, .restRep: 0...3599
        case .prep: 0...300
        }
    }

    var step: Int { self == .reps || self == .sets ? 1 : 5 }
}

/// Thông báo trạng thái hiển thị dưới nội dung (quyền Sức khỏe, âm thanh, Live Activity).
struct WorkoutNotice: Identifiable, Equatable {
    let message: String
    let systemImage: String
    var id: String { systemImage + message }
}

// MARK: - Âm thanh (riêng iOS)

/// Nút tắt/bật tiếng tích ở góc phải, như `#muteS`/`#muteT` của PWA.
struct TickMuteButton: View {
    @Binding var volume: Float

    var body: some View {
        Button {
            volume = volume > 0 ? 0 : 0.45
        } label: {
            Image(systemName: volume > 0 ? "speaker.wave.2.fill" : "speaker.slash.fill")
        }
        .buttonStyle(BamIconButtonStyle())
        .accessibilityLabel(volume > 0 ? "Mute countdown ticks" : "Unmute countdown ticks")
    }
}

/// Thanh âm lượng tiếng tích 3 giây cuối mỗi pha.
struct TickVolumeRow: View {
    @Binding var volume: Float

    var body: some View {
        BamFieldRow(title: "Tick volume", hint: "Ticks in the last 3 seconds of each phase") {
            Slider(value: $volume, in: 0...1, step: 0.05) {
                Text("Countdown tick volume")
            } minimumValueLabel: {
                Image(systemName: "speaker.fill").foregroundStyle(BamColor.textSecondary)
            } maximumValueLabel: {
                Image(systemName: "speaker.wave.3.fill").foregroundStyle(BamColor.textSecondary)
            }
            .tint(BamColor.action)
            .frame(minWidth: 140, maxWidth: 180, minHeight: BamLayout.minTarget)
            .accessibilityValue("\(Int((volume * 100).rounded())) percent")
        }
    }
}

#Preview("Cài đặt · 390") {
    @Previewable @State var config = WorkoutConfig(restRep: 30)
    @Previewable @State var volume: Float = 0.45
    @Previewable @State var awake = true
    @Previewable @State var health = true
    SettingsView(config: $config, tickVolume: $volume, keepScreenAwake: $awake, saveToHealth: $health) {}
        .preferredColorScheme(.dark)
}

#Preview("Cài đặt · 320", traits: .fixedLayout(width: 320, height: 640)) {
    @Previewable @State var config = WorkoutConfig(restRep: 30)
    @Previewable @State var volume: Float = 0
    @Previewable @State var awake = false
    @Previewable @State var health = false
    SettingsView(config: $config, tickVolume: $volume, keepScreenAwake: $awake, saveToHealth: $health,
                 notices: [WorkoutNotice(message: "Health permission to write Workouts is missing.", systemImage: "heart.text.clipboard")]) {}
        .preferredColorScheme(.dark)
}

#Preview("Cài đặt · chữ trợ năng") {
    @Previewable @State var config = WorkoutConfig(restRep: 30)
    @Previewable @State var volume: Float = 0.45
    @Previewable @State var awake = true
    @Previewable @State var health = true
    SettingsView(config: $config, tickVolume: $volume, keepScreenAwake: $awake, saveToHealth: $health) {}
        .environment(\.dynamicTypeSize, .accessibility3)
        .preferredColorScheme(.dark)
}
