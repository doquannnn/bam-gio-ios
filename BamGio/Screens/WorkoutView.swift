import SwiftUI

/// Màn hình Đang tập và Hoàn thành. Hoàn thành là một trạng thái của màn này, như PWA.
/// Thời gian luôn tính từ mốc trong `WorkoutSession`; TimelineView chỉ quyết định lúc vẽ lại.
struct WorkoutView: View {
    let session: WorkoutSession
    @Binding var tickVolume: Float
    var notices: [WorkoutNotice] = []
    var isBusy = false
    /// Bật "Save to Health": hộp Kết thúc cho chọn lưu hoặc không; tắt: chỉ một nút "End Workout".
    var savesWorkout = true
    let onTogglePause: () -> Void
    let onSkip: () -> Void
    /// `true`: lưu buổi tập vào Sức khỏe; `false`: bỏ, không ghi gì.
    let onEnd: (_ saveToHealth: Bool) -> Void
    let onRestart: () -> Void
    let onSettings: () -> Void
    var onFinished: () -> Void = {}

    @State private var confirmEnd = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { timeline in
            let snapshot = WorkoutSnapshot(session: session, now: timeline.date)
            GeometryReader { proxy in
                ScrollView {
                    BamScreenContent {
                        VStack(spacing: 0) {
                            topBar(snapshot)
                            Spacer(minLength: BamSpace.s8)
                            center(snapshot)
                            Spacer(minLength: BamSpace.s8)
                            bottom(snapshot)
                        }
                        .padding(.top, BamSpace.s4)
                        .padding(.bottom, 28)
                        .frame(minHeight: proxy.size.height)
                    }
                }
            }
            .onChange(of: snapshot.isDone) { _, done in
                guard done else { return }
                // Buổi tập tự hết và đã lưu: hộp hỏi lưu/không lưu không còn ý nghĩa.
                confirmEnd = false
                onFinished()
            }
            .onChange(of: snapshot.announcement) { _, text in
                // Chỉ đọc khi đổi pha/trạng thái, không đọc từng giây.
                AccessibilityNotification.Announcement(text).post()
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: BamMotion.state), value: snapshot.kind)
        }
        .background(BamColor.background.ignoresSafeArea())
        .confirmationDialog("End this workout?", isPresented: $confirmEnd, titleVisibility: .visible) {
            if savesWorkout {
                Button("End and Save to Health") { onEnd(true) }
                Button("End Without Saving", role: .destructive) { onEnd(false) }
            } else {
                Button("End Workout", role: .destructive) { onEnd(false) }
            }
        } message: {
            if savesWorkout {
                Text("Save this workout to the Health app, or end it without saving.")
            }
        }
    }

    // MARK: Vùng trên

    private func topBar(_ snapshot: WorkoutSnapshot) -> some View {
        HStack(spacing: BamSpace.s2) {
            if !snapshot.isDone {
                if snapshot.isPaused {
                    BamStatusPill(text: "Paused", systemImage: "pause.fill", tone: .info)
                } else {
                    BamStatusPill(text: "Workout in progress", systemImage: "figure.strengthtraining.functional")
                }
            }
            Spacer(minLength: 0)
            TickMuteButton(volume: $tickVolume)
        }
    }

    // MARK: Vòng đếm

    private func center(_ snapshot: WorkoutSnapshot) -> some View {
        VStack(spacing: BamSpace.s6) {
            BamProgressRing(fraction: snapshot.phaseFraction, color: snapshot.kind.colors.main,
                            track: snapshot.kind.colors.soft) {
                if snapshot.isDone {
                    completion
                } else {
                    running(snapshot)
                }
            }
            if let next = snapshot.nextLine {
                Text(next)
                    .bamFont(.line)
                    .foregroundStyle(BamColor.textSecondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func running(_ snapshot: WorkoutSnapshot) -> some View {
        VStack(spacing: 6) {
            BamPhaseBadge(kind: snapshot.kind)
            Text(snapshot.kind.encouragement)
                .bamFont(.small)
                .foregroundStyle(BamColor.textSecondary)
            Text(snapshot.countdownText)
                .bamFont(snapshot.countdownHasMinutes ? .countdownMinutes : .countdown)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                // Số tô màu pha như số liệu của Fitness; badge pha phía trên vẫn ghi tên pha.
                .foregroundStyle(snapshot.kind.colors.main)
                .contentTransition(.numericText(countsDown: true))
                .accessibilityLabel("\(snapshot.countdownText) left in \(snapshot.kind.title)")
                .accessibilityAddTraits(.updatesFrequently)
            Text(snapshot.repSet)
                .bamFont(.small)
                .foregroundStyle(BamColor.textSecondary)
            if snapshot.isPaused {
                Text("Paused")
                    .bamFont(.smallEmphasis)
                    .foregroundStyle(BamColor.link)
            }
        }
        .multilineTextAlignment(.center)
    }

    private var completion: some View {
        VStack(spacing: BamSpace.s2) {
            Image(systemName: "trophy")
                .font(.system(size: BamIconSize.badge, weight: .medium))
                .foregroundStyle(WorkoutPhaseKind.work.colors.main)
                .padding(BamSpace.s4)
                .background(WorkoutPhaseKind.work.colors.soft,
                            in: RoundedRectangle(cornerRadius: BamRadius.badge, style: .continuous))
                .padding(.bottom, BamSpace.s2)
                .accessibilityHidden(true)
            Text("Done!")
                .bamFont(.doneTitle)
                .foregroundStyle(BamColor.text)
                .accessibilityAddTraits(.isHeader)
            Text("You finished your workout.")
                .bamFont(.small)
                .foregroundStyle(BamColor.textSecondary)
            FlowLayout(horizontalSpacing: BamSpace.s5, verticalSpacing: BamSpace.s2) {
                finishMetric("\(session.config.totalSets)", title: "Total sets")
                finishMetric(workoutTime(session.total), title: "Time")
            }
            .padding(.top, BamSpace.s3)
        }
        .multilineTextAlignment(.center)
    }

    private func finishMetric(_ value: String, title: String) -> some View {
        VStack(spacing: 3) {
            Text(value).bamFont(.finishMetric).monospacedDigit().foregroundStyle(BamColor.text)
            Text(title).bamFont(.caption).foregroundStyle(BamColor.textSecondary)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Vùng dưới

    private func bottom(_ snapshot: WorkoutSnapshot) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text("Elapsed \(workoutTime(snapshot.elapsed))")
                Spacer(minLength: BamSpace.s3)
                Text("Remaining \(workoutTime(snapshot.remaining))")
            }
            .bamFont(.small)
            .monospacedDigit()
            .foregroundStyle(BamColor.textSecondary)
            .padding(.bottom, 10)
            BamPhaseTimeline(phases: snapshot.phases, progress: snapshot.totalFraction)

            if snapshot.isDone {
                doneControls
            } else {
                sessionControls(snapshot)
                TickVolumeRow(volume: $tickVolume)
                    .padding(.top, BamSpace.s2)
            }

            ForEach(notices) { BamNotice(message: $0.message, systemImage: $0.systemImage).padding(.top, BamSpace.s3) }
        }
        .disabled(isBusy)
    }

    private func sessionControls(_ snapshot: WorkoutSnapshot) -> some View {
        // Một container để ba khối kính lấy mẫu nền chung và hoà vào nhau khi nhấn.
        GlassEffectContainer(spacing: BamGlass.containerSpacing) {
            FlowLayout(horizontalSpacing: BamSpace.s8, verticalSpacing: BamSpace.s4) {
                BamSessionControl(title: "End", systemImage: "stop.fill") { confirmEnd = true }
                BamSessionControl(title: snapshot.isPaused ? "Resume" : "Pause",
                                  systemImage: snapshot.isPaused ? "play.fill" : "pause.fill",
                                  isPrimary: true, action: onTogglePause)
                BamSessionControl(title: "Skip", systemImage: "forward.end.fill", action: onSkip)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, BamSpace.s6)
    }

    private var doneControls: some View {
        GlassEffectContainer(spacing: BamGlass.containerSpacing) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: BamSpace.s3) { doneButtons }
                VStack(spacing: BamSpace.s3) { doneButtons }
            }
        }
        .padding(.top, BamSpace.s6)
    }

    @ViewBuilder private var doneButtons: some View {
        Button("Go Again", action: onRestart)
            .buttonStyle(BamPillButtonStyle())
        Button("Settings", action: onSettings)
            .buttonStyle(BamPillButtonStyle(prominence: .secondary))
    }
}

/// Giá trị hiển thị của một thời điểm, tính một lần cho mỗi lần vẽ.
struct WorkoutSnapshot {
    let phases: [WorkoutPhase]
    let phase: WorkoutPhase?
    let elapsed: TimeInterval
    let remaining: TimeInterval
    let isPaused: Bool
    let config: WorkoutConfig

    init(session: WorkoutSession, now: Date) {
        let phases = session.config.phases
        let elapsed = session.elapsed(at: now)
        self.phases = phases
        self.elapsed = elapsed
        phase = phases.first { elapsed < $0.end }
        remaining = session.remaining(at: now)
        isPaused = session.startedAt == nil
        config = session.config
    }

    var isDone: Bool { phase == nil }
    var kind: WorkoutPhaseKind { phase?.kind ?? .work }
    var total: TimeInterval { phases.last?.end ?? 0 }
    var totalFraction: Double { total > 0 ? elapsed / total : 0 }

    var phaseFraction: Double {
        guard let phase else { return 1 }
        return (elapsed - phase.start) / max(0.001, phase.end - phase.start)
    }

    private var phaseSecondsLeft: Int { Int(ceil(max(0, (phase?.end ?? 0) - elapsed))) }
    var countdownHasMinutes: Bool { phaseSecondsLeft >= 60 }
    var countdownText: String {
        countdownHasMinutes ? workoutTime(Double(phaseSecondsLeft)) : String(phaseSecondsLeft)
    }

    var repSet: String {
        guard let phase else { return "" }
        return config.repSetDescription(for: phase, in: phases)
    }

    var nextLine: String? {
        guard let phase else { return nil }
        return "Next: " + phases.nextDescription(after: phase)
    }

    var announcement: String {
        guard phase != nil else { return "Workout complete" }
        return kind.title + (isPaused ? ", paused" : "") + ". " + repSet
    }
}

// MARK: - Preview

private func previewSession(elapsed: TimeInterval, paused: Bool, config: WorkoutConfig = WorkoutConfig(restRep: 30)) -> WorkoutSession {
    var session = WorkoutSession(config: config, now: .now)
    session.pause(at: .now)
    session.accumulated = elapsed
    if !paused { session.resume(at: .now) }
    return session
}

private struct WorkoutPreview: View {
    let session: WorkoutSession
    @State private var volume: Float = 0.45

    var body: some View {
        WorkoutView(session: session, tickVolume: $volume,
                    onTogglePause: {}, onSkip: {}, onEnd: { _ in }, onRestart: {}, onSettings: {})
            .preferredColorScheme(.dark)
    }
}

#Preview("Chuẩn bị") { WorkoutPreview(session: previewSession(elapsed: 3, paused: false)) }
#Preview("Tập") { WorkoutPreview(session: previewSession(elapsed: 18, paused: false)) }
#Preview("Nghỉ hiệp") { WorkoutPreview(session: previewSession(elapsed: 40, paused: false)) }
#Preview("Nghỉ rep") { WorkoutPreview(session: previewSession(elapsed: 190, paused: false)) }
#Preview("Tạm dừng · 430", traits: .fixedLayout(width: 430, height: 932)) {
    WorkoutPreview(session: previewSession(elapsed: 40, paused: true))
}
#Preview("Có phút") {
    WorkoutPreview(session: previewSession(elapsed: 12, paused: true, config: WorkoutConfig(work: 3599)))
}
#Preview("Hoàn thành · 320", traits: .fixedLayout(width: 320, height: 568)) {
    WorkoutPreview(session: previewSession(elapsed: 565, paused: true))
}
#Preview("Tập · chữ trợ năng") {
    WorkoutPreview(session: previewSession(elapsed: 18, paused: true))
        .environment(\.dynamicTypeSize, .accessibility3)
}
