import SwiftUI

@main
struct BamGioApp: App {
    @StateObject private var store = WorkoutStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView(store: store)
                .preferredColorScheme(.light)
                .task { await store.restore() }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { Task { await store.restore() } }
                }
        }
    }
}

private enum BamGioStyle {
    static let background = Color(red: 0.945, green: 0.957, blue: 0.980)
    static let surface = Color.white
    static let text = Color(red: 0.125, green: 0.141, blue: 0.133)
    static let secondary = Color(red: 0.325, green: 0.357, blue: 0.349)
    static let action = Color(red: 0.043, green: 0.341, blue: 0.816)
    static let metric = Color(red: 0.592, green: 0.933, blue: 0.890)
    static let onMetric = Color(red: 0.000, green: 0.302, blue: 0.278)
    static let border = Color(red: 0.886, green: 0.906, blue: 0.933)
    static let track = Color(red: 0.863, green: 0.894, blue: 0.910)

    static func phase(_ title: String) -> (main: Color, soft: Color) {
        switch title {
        case "Chuẩn bị":
            (Color(red: 0.510, green: 0.333, blue: 0.000), Color(red: 1.000, green: 0.941, blue: 0.808))
        case "Nghỉ giữa hiệp":
            (action, Color(red: 0.910, green: 0.941, blue: 0.996))
        case "Nghỉ giữa rep":
            (Color(red: 0.396, green: 0.314, blue: 0.608), Color(red: 0.941, green: 0.918, blue: 0.980))
        default:
            (Color(red: 0.000, green: 0.435, blue: 0.396), Color(red: 0.835, green: 0.957, blue: 0.910))
        }
    }
}

struct ContentView: View {
    @ObservedObject var store: WorkoutStore
    @State private var confirmStop = false

    var body: some View {
        NavigationStack {
            Group {
                if let session = store.session {
                    workoutScreen(session)
                } else {
                    settingsScreen
                }
            }
            .background(BamGioStyle.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .confirmationDialog("Kết thúc buổi tập này?", isPresented: $confirmStop, titleVisibility: .visible) {
                Button("Kết thúc và lưu buổi tập", role: .destructive) { Task { await store.reset() } }
            }
        }
        .tint(BamGioStyle.action)
    }

    private var settingsScreen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Bấm giờ tập luyện")
                            .font(.system(size: 26, weight: .semibold, design: .rounded))
                            .tracking(-0.6)
                            .foregroundStyle(BamGioStyle.text)
                        Text("Một buổi tập, theo nhịp của bạn.")
                            .font(.subheadline)
                            .foregroundStyle(BamGioStyle.secondary)
                    }
                    Spacer(minLength: 0)
                    Button {
                        store.countdownTickVolume = store.countdownTickVolume > 0 ? 0 : 0.45
                    } label: {
                        Image(systemName: store.countdownTickVolume > 0 ? "speaker.wave.2.fill" : "speaker.slash.fill")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundStyle(BamGioStyle.text)
                            .frame(width: 48, height: 48)
                            .background(BamGioStyle.background, in: Circle())
                    }
                    .accessibilityLabel(store.countdownTickVolume > 0 ? "Tắt tiếng tích" : "Bật tiếng tích")
                }
                .padding(.bottom, 24)

                let total = store.config.phases.last?.end ?? 0
                HStack(spacing: 12) {
                    MetricCard(title: "Tổng thời gian", value: workoutTime(total))
                    MetricCard(title: "Tổng số hiệp", value: "\(store.config.reps * store.config.sets)", suffix: "hiệp")
                }
                .padding(.bottom, 28)

                settingsGroup("Số lượng") {
                    NumberSettingRow(title: "Số rep", hint: "Mỗi rep gồm nhiều hiệp", value: binding(\.reps), range: 1...99, step: 1)
                    NumberSettingRow(title: "Số hiệp mỗi rep", hint: "Số lần tập trong một rep", value: binding(\.sets), range: 1...99, step: 1)
                }

                settingsGroup("Thời gian", note: "Đơn vị giây · Nút +/− thay đổi 5 giây") {
                    NumberSettingRow(title: "Thời gian mỗi hiệp", hint: "Giây tập trong 1 hiệp", value: binding(\.work), range: 1...3599, step: 5)
                    NumberSettingRow(title: "Nghỉ giữa các hiệp", hint: "Trong cùng một rep", value: binding(\.restSet), range: 0...3599, step: 5)
                    NumberSettingRow(title: "Nghỉ giữa các rep", hint: "Sau khi xong hết hiệp của một rep", value: binding(\.restRep), range: 0...3599, step: 5)
                    NumberSettingRow(title: "Chuẩn bị trước khi bắt đầu", hint: "Đếm ngược trước hiệp đầu tiên", value: binding(\.prep), range: 0...300, step: 5)
                }

                settingsGroup("Thiết bị") {
                    VolumeSettingRow(volume: $store.countdownTickVolume)
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: "heart.text.clipboard")
                            .foregroundStyle(BamGioStyle.secondary)
                            .frame(width: 22)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Theo dõi buổi tập")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(BamGioStyle.text)
                            Text("Lưu vào Sức khỏe; chỉ xin quyền ghi Buổi tập.")
                                .font(.caption)
                                .foregroundStyle(BamGioStyle.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.vertical, 16)
                    .overlay(alignment: .top) { BamGioStyle.border.frame(height: 1) }
                }

                settingsGroup("Cấu trúc buổi tập") {
                    VStack(alignment: .leading, spacing: 14) {
                        PhaseTimeline(phases: store.config.phases)
                            .frame(height: 10)
                        HStack(spacing: 12) {
                            LegendItem(title: "Chuẩn bị", color: BamGioStyle.phase("Chuẩn bị").main)
                            LegendItem(title: "Tập", color: BamGioStyle.phase("Tập").main)
                            LegendItem(title: "Nghỉ hiệp", color: BamGioStyle.phase("Nghỉ giữa hiệp").main)
                            LegendItem(title: "Nghỉ rep", color: BamGioStyle.phase("Nghỉ giữa rep").main)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        Text(structureDescription)
                            .font(.caption)
                            .lineSpacing(3)
                            .foregroundStyle(BamGioStyle.secondary)
                    }
                    .padding(20)
                }

                if let message = store.healthMessage { StatusMessage(message: message, icon: "heart.text.clipboard") }
                if let message = store.audioMessage { StatusMessage(message: message, icon: "speaker.slash") }
                if let message = store.activityMessage { StatusMessage(message: message, icon: "info.circle") }
                Label("Theo dõi rep, hiệp và thời gian từng pha ngay trên màn hình khóa.", systemImage: "lock.iphone")
                    .font(.footnote)
                    .foregroundStyle(BamGioStyle.secondary)
                    .padding(.top, 22)
                    .padding(.bottom, 112)
            }
            .frame(maxWidth: 448)
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button { Task { await store.start() } } label: {
                Label("Bắt đầu", systemImage: "play.fill")
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .foregroundStyle(.white)
                    .background(BamGioStyle.action, in: Capsule())
            }
            .disabled(store.updating)
            .padding(.horizontal, 20)
            .padding(.top, 14)
            .padding(.bottom, 10)
            .frame(maxWidth: 448)
            .frame(maxWidth: .infinity)
            .background(BamGioStyle.background)
        }
    }

    private var structureDescription: String {
        let config = store.config.normalized
        let betweenSets = config.sets > 1 && config.restSet > 0 ? ", nghỉ \(config.restSet)s giữa các hiệp" : ""
        let betweenReps = config.reps > 1 && config.restRep > 0
            ? " Hết một rep nghỉ \(config.restRep)s rồi sang rep tiếp theo." : ""
        return "Mỗi rep gồm \(config.sets) hiệp × \(config.work)s\(betweenSets).\(betweenReps)"
    }

    private func binding(_ keyPath: WritableKeyPath<WorkoutConfig, Int>) -> Binding<Int> {
        Binding(
            get: { store.config[keyPath: keyPath] },
            set: { store.config[keyPath: keyPath] = $0 }
        )
    }

    private func settingsGroup<Content: View>(
        _ title: String,
        note: String? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.system(size: 20, weight: .semibold, design: .rounded))
                .tracking(-0.3)
                .foregroundStyle(BamGioStyle.text)
                .padding(.leading, 4)
                .padding(.bottom, 12)
            if let note {
                Text(note)
                    .font(.subheadline)
                    .foregroundStyle(BamGioStyle.secondary)
                    .padding(.horizontal, 4)
                    .padding(.bottom, 12)
            }
            VStack(spacing: 0, content: content)
                .padding(.horizontal, 16)
                .background(BamGioStyle.surface, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        }
        .padding(.top, 24)
    }

    private func workoutScreen(_ session: WorkoutSession) -> some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { timeline in
            let now = timeline.date
            let phase = session.phase(at: now)
            let done = phase == nil
            let paused = session.startedAt == nil
            let phaseTitle = done ? "Tập" : phase!.title
            let phaseColors = BamGioStyle.phase(phaseTitle)
            let elapsed = session.elapsed(at: now)
            let phaseFraction: CGFloat = phase.map { value in
                CGFloat(min(1, max(0, (elapsed - value.start) / max(0.001, value.end - value.start))))
            } ?? 1

            ScrollView {
                VStack(spacing: 0) {
                    HStack {
                        Label("Buổi tập", systemImage: "figure.run")
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, 14)
                            .frame(minHeight: 48)
                            .background(BamGioStyle.background, in: Capsule())
                        Spacer()
                        if !done {
                            Text(paused ? "Đang tạm dừng" : "Buổi tập đang chạy")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(BamGioStyle.onMetric)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 8)
                                .background(BamGioStyle.phase("Tập").soft, in: Capsule())
                        }
                    }
                    .foregroundStyle(BamGioStyle.text)
                    .padding(.bottom, 12)

                    Spacer(minLength: 28)
                    ZStack {
                        Circle().stroke(BamGioStyle.track, lineWidth: 10)
                        Circle()
                            .trim(from: 0, to: phaseFraction)
                            .stroke(phaseColors.main, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        if done {
                            completionContent(session)
                        } else {
                            VStack(spacing: 7) {
                                Text(phaseTitle)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(phaseColors.main)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 7)
                                    .background(phaseColors.soft, in: Capsule())
                                Text(phaseSubtitle(phase, config: session.config))
                                    .font(.subheadline)
                                    .foregroundStyle(BamGioStyle.secondary)
                                    .multilineTextAlignment(.center)
                                Text(phaseCountdown(max(0, (phase?.end ?? 0) - elapsed)))
                                    .font(.system(size: 76, weight: .medium, design: .rounded))
                                    .tracking(-4)
                                    .monospacedDigit()
                                    .minimumScaleFactor(0.55)
                                    .lineLimit(1)
                                    .foregroundStyle(BamGioStyle.text)
                                    .contentTransition(.numericText())
                                if paused {
                                    Text("Tạm dừng")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(BamGioStyle.action)
                                }
                            }
                            .padding(26)
                        }
                    }
                    .frame(maxWidth: 320)
                    .aspectRatio(1, contentMode: .fit)
                    .padding(.horizontal, 20)
                    .frame(maxWidth: .infinity)

                    if !done {
                        Text(nextDescription(after: phase, config: session.config))
                            .font(.subheadline)
                            .foregroundStyle(BamGioStyle.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.top, 24)
                    }
                    Spacer(minLength: 32)

                    VStack(spacing: 0) {
                        HStack {
                            Text("Đã qua \(workoutTime(elapsed))")
                            Spacer(minLength: 12)
                            Text("Còn lại \(workoutTime(session.remaining(at: now)))")
                        }
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(BamGioStyle.secondary)
                        .padding(.bottom, 10)
                        PhaseTimeline(phases: session.config.phases, progress: session.total > 0 ? elapsed / session.total : 0)
                            .frame(height: 10)

                        if !done {
                            HStack(alignment: .top, spacing: 28) {
                                TimerControl(title: "Kết thúc", icon: "stop.fill") {
                                    confirmStop = true
                                }
                                Button { Task { await store.togglePause() } } label: {
                                    Image(systemName: paused ? "play.fill" : "pause.fill")
                                        .font(.system(size: 26, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .frame(width: 80, height: 80)
                                        .background(BamGioStyle.action, in: Circle())
                                        .padding(.top, 2)
                                }
                                .accessibilityLabel(paused ? "Tiếp tục" : "Tạm dừng")
                                TimerControl(title: "Bỏ qua", icon: "forward.end.fill") {
                                    Task { await store.skip() }
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.top, 24)

                            VolumeSettingRow(volume: $store.countdownTickVolume)
                                .padding(.top, 20)
                        } else {
                            HStack(spacing: 12) {
                                Button { Task { await store.reset(); await store.start() } } label: {
                                    Text("Tập lại")
                                        .font(.body.weight(.semibold))
                                        .frame(maxWidth: .infinity, minHeight: 56)
                                        .foregroundStyle(.white)
                                    .background(BamGioStyle.action, in: Capsule())
                                }
                                Button { Task { await store.reset() } } label: {
                                    Text("Cài đặt")
                                        .font(.body.weight(.semibold))
                                        .frame(maxWidth: .infinity, minHeight: 56)
                                        .foregroundStyle(BamGioStyle.text)
                                        .background(BamGioStyle.background, in: Capsule())
                                }
                            }
                            .padding(.top, 24)
                        }

                        if let message = store.healthMessage { StatusMessage(message: message, icon: "heart.text.clipboard") }
                        if let message = store.audioMessage { StatusMessage(message: message, icon: "speaker.slash") }
                        if let message = store.activityMessage { StatusMessage(message: message, icon: "info.circle") }
                    }
                    .padding(.bottom, 30)
                    .disabled(store.updating)
                    .frame(maxWidth: 448)
                    .frame(maxWidth: .infinity)
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: 448)
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .frame(maxWidth: .infinity, minHeight: 0, alignment: .top)
            }
            .onChange(of: session.remaining(at: now) <= 0) { _, finished in
                if finished { Task { await store.synchronize() } }
            }
            .animation(.easeInOut(duration: 0.18), value: phaseTitle)
        }
        .background(BamGioStyle.surface.ignoresSafeArea())
    }

    private func completionContent(_ session: WorkoutSession) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "trophy.fill")
                .font(.system(size: 36, weight: .medium))
                .foregroundStyle(BamGioStyle.onMetric)
                .padding(16)
                .background(BamGioStyle.phase("Tập").soft, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            Text("Hoàn thành!")
                .font(.system(size: 27, weight: .semibold, design: .rounded))
                .tracking(-0.6)
                .foregroundStyle(BamGioStyle.text)
            Text("Bạn đã hoàn tất buổi tập.")
                .font(.subheadline)
                .foregroundStyle(BamGioStyle.secondary)
                .multilineTextAlignment(.center)
            HStack(spacing: 24) {
                completionMetric("Tổng hiệp", value: "\(session.config.reps * session.config.sets)")
                completionMetric("Thời gian", value: workoutTime(session.total))
            }
            .padding(.top, 8)
        }
        .padding(24)
    }

    private func completionMetric(_ title: String, value: String) -> some View {
        VStack(spacing: 3) {
            Text(value).font(.system(size: 25, weight: .semibold, design: .rounded)).monospacedDigit()
            Text(title).font(.caption).foregroundStyle(BamGioStyle.secondary)
        }
        .foregroundStyle(BamGioStyle.text)
    }

    private func phaseSubtitle(_ phase: WorkoutPhase?, config: WorkoutConfig) -> String {
        guard let phase else { return "" }
        return "Rep \(phase.rep)/\(config.reps) · Hiệp \(phase.set)/\(config.sets)"
    }

    private func phaseCountdown(_ seconds: TimeInterval) -> String {
        let rounded = Int(ceil(max(0, seconds)))
        return rounded >= 60 ? workoutTime(Double(rounded)) : String(rounded)
    }

    private func nextDescription(after phase: WorkoutPhase?, config: WorkoutConfig) -> String {
        guard let phase else { return "" }
        let nextRep: Int
        let nextSet: Int
        if phase.title == "Chuẩn bị" {
            nextRep = 1
            nextSet = 1
        } else if phase.title == "Nghỉ giữa hiệp" {
            nextRep = phase.rep
            nextSet = phase.set + 1
        } else if phase.title == "Nghỉ giữa rep" {
            nextRep = phase.rep + 1
            nextSet = 1
        } else if phase.set < config.sets {
            if config.restSet > 0 { return "Tiếp theo: Nghỉ giữa hiệp" }
            nextRep = phase.rep
            nextSet = phase.set + 1
        } else if phase.rep < config.reps {
            if config.restRep > 0 { return "Tiếp theo: Nghỉ giữa rep" }
            nextRep = phase.rep + 1
            nextSet = 1
        } else {
            return "Tiếp theo: Hoàn thành buổi tập"
        }
        return "Tiếp theo: Tập · Rep \(nextRep)/\(config.reps) · Hiệp \(nextSet)/\(config.sets)"
    }
}

private struct MetricCard: View {
    let title: String
    let value: String
    var suffix: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.subheadline).foregroundStyle(BamGioStyle.onMetric)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value)
                    .font(.system(size: 31, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .minimumScaleFactor(0.65)
                    .lineLimit(1)
                if let suffix { Text(suffix).font(.subheadline.weight(.medium)) }
            }
            .foregroundStyle(BamGioStyle.onMetric)
        }
        .frame(maxWidth: .infinity, minHeight: 84, alignment: .leading)
        .padding(18)
        .background(BamGioStyle.metric, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
    }
}

private struct NumberSettingRow: View {
    let title: String
    let hint: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    let step: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(BamGioStyle.text)
                    Text(hint).font(.caption).foregroundStyle(BamGioStyle.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                HStack(spacing: 6) {
                    stepButton("minus", enabled: value > range.lowerBound) {
                        value = max(range.lowerBound, value - step)
                    }
                    Text("\(value)")
                        .font(.system(size: 20, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(BamGioStyle.text)
                        .frame(minWidth: 40)
                        .accessibilityLabel(title)
                    stepButton("plus", enabled: value < range.upperBound) {
                        value = min(range.upperBound, value + step)
                    }
                }
            }
        }
        .padding(.vertical, 15)
        .overlay(alignment: .bottom) { BamGioStyle.border.frame(height: 1) }
    }

    private func stepButton(_ icon: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(enabled ? BamGioStyle.text : BamGioStyle.secondary.opacity(0.45))
                .frame(width: 42, height: 42)
                .background(BamGioStyle.background, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .disabled(!enabled)
        .accessibilityLabel(icon == "plus" ? "Tăng \(title)" : "Giảm \(title)")
    }
}

private struct VolumeSettingRow: View {
    @Binding var volume: Float

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: volume > 0 ? "speaker.wave.2.fill" : "speaker.slash.fill")
                .foregroundStyle(volume > 0 ? BamGioStyle.action : BamGioStyle.secondary)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 4) {
                Text("Âm lượng tiếng tích")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(BamGioStyle.text)
                Text("Tích ở 3 giây cuối của mỗi pha")
                    .font(.caption)
                    .foregroundStyle(BamGioStyle.secondary)
            }
            Slider(value: $volume, in: 0...1, step: 0.05)
                .tint(BamGioStyle.action)
                .frame(maxWidth: 112)
                .accessibilityLabel("Âm lượng tiếng tích cuối pha")
                .accessibilityValue("\(Int(volume * 100)) phần trăm")
        }
        .padding(.vertical, 14)
    }
}

private struct PhaseTimeline: View {
    let phases: [WorkoutPhase]
    var progress: TimeInterval? = nil

    private var visiblePhases: [WorkoutPhase] {
        guard phases.count > 160 else { return phases }
        return [WorkoutPhase(title: "Tập", rep: 1, set: 1, start: 0, end: phases.last?.end ?? 1)]
    }

    var body: some View {
        GeometryReader { geometry in
            let total = max(0.001, phases.last?.end ?? 1)
            ZStack(alignment: .trailing) {
                HStack(spacing: 1) {
                    ForEach(Array(visiblePhases.enumerated()), id: \.offset) { _, phase in
                        BamGioStyle.phase(phase.title).main
                            .frame(width: max(1, geometry.size.width * (phase.end - phase.start) / total))
                    }
                }
                if let progress {
                    BamGioStyle.track.opacity(0.9)
                        .frame(width: geometry.size.width * CGFloat(max(0, 1 - min(1, progress))))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(BamGioStyle.track, in: Capsule())
            .clipShape(Capsule())
        }
        .accessibilityHidden(true)
    }
}

private struct LegendItem: View {
    let title: String
    let color: Color

    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(title).font(.caption).foregroundStyle(BamGioStyle.secondary)
        }
    }
}

private struct TimerControl: View {
    let title: String
    let icon: String
    var disabled = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 21, weight: .medium))
                    .foregroundStyle(BamGioStyle.text)
                    .frame(width: 56, height: 56)
                    .background(BamGioStyle.background, in: Circle())
                Text(title).font(.subheadline).foregroundStyle(BamGioStyle.secondary)
            }
        }
        .disabled(disabled)
    }
}

private struct StatusMessage: View {
    let message: String
    let icon: String

    var body: some View {
        Label(message, systemImage: icon)
            .font(.footnote)
            .foregroundStyle(.orange)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 14)
            .fixedSize(horizontal: false, vertical: true)
    }
}
