import ActivityKit
import SwiftUI
import WidgetKit

private struct PhaseCountdown: View {
    let state: WorkoutAttributes.ContentState
    let stale: Bool

    var body: some View {
        if state.finished {
            Text("Xong!")
        } else if stale || state.phase == nil {
            Text("—:—")
        } else if let phase = state.phase {
            if let remaining = phase.pausedRemaining {
                Text(workoutTime(remaining))
            } else {
                Text(timerInterval: phase.start...max(phase.start, phase.end), countsDown: true)
            }
        }
    }
}

private struct WorkoutProgress: View {
    let state: WorkoutAttributes.ContentState

    var body: some View {
        if state.finished {
            ProgressView(value: 1)
        } else if let remaining = state.pausedRemaining {
            let duration = state.end.timeIntervalSince(state.start)
            ProgressView(value: duration > 0 ? min(1, max(0, 1 - remaining / duration)) : 0)
        } else {
            ProgressView(timerInterval: state.start...max(state.start, state.end), countsDown: false) {
                EmptyView()
            } currentValueLabel: {
                EmptyView()
            }
        }
    }
}

private struct PhaseSummary: View {
    let context: ActivityViewContext<WorkoutAttributes>
    private var phase: WorkoutPhaseDisplay? { context.state.phase }
    private var stale: Bool { context.isStale && context.state.pausedRemaining == nil }
    private var tint: Color { phase?.isRest == true ? .orange : .mint }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(context.state.finished ? "Hoàn thành!" : stale ? "Mở app để cập nhật" : phase?.title ?? "Bấm Giờ")
                        .font(.headline).foregroundStyle(tint)
                    if !stale, let phase {
                        Text(phase.position).font(.subheadline).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    if context.state.pausedRemaining != nil {
                        Label("Tạm dừng", systemImage: "pause.fill").font(.caption)
                    }
                }
                Spacer(minLength: 12)
                PhaseCountdown(state: context.state, stale: stale)
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .monospacedDigit().frame(width: 112).minimumScaleFactor(0.6)
                    .accessibilityLabel("Thời gian còn lại của pha")
            }
            WorkoutProgress(state: context.state).tint(.mint)
                .accessibilityLabel("Tiến độ toàn buổi")
        }
    }
}

@main
struct BamGioActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutAttributes.self) { context in
            PhaseSummary(context: context)
                .padding(16)
                .activityBackgroundTint(Color(red: 0.06, green: 0.12, blue: 0.14))
                .activitySystemActionForegroundColor(.white)
                .foregroundStyle(.white)
                .widgetURL(URL(string: "bamgio://workout"))
        } dynamicIsland: { context in
            let stale = context.isStale && context.state.pausedRemaining == nil
            let phase = context.state.phase
            return DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    PhaseSummary(context: context).padding(.horizontal, 4)
                }
            } compactLeading: {
                HStack(spacing: 3) {
                    Image(systemName: context.state.pausedRemaining != nil ? "pause.fill" : phase?.isRest == true ? "cup.and.saucer.fill" : "figure.strengthtraining.functional")
                    Text(stale ? "…" : phase?.compactPosition ?? "Tập")
                        .font(.system(size: 10, weight: .semibold)).monospacedDigit()
                }.foregroundStyle(phase?.isRest == true ? .orange : .mint)
                    .accessibilityLabel(stale ? "Mở app để cập nhật" : "\(phase?.title ?? "") · \(phase?.position ?? "")")
            } compactTrailing: {
                PhaseCountdown(state: context.state, stale: stale)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .monospacedDigit().frame(width: 48).minimumScaleFactor(0.7)
            } minimal: {
                PhaseCountdown(state: context.state, stale: stale)
                    .font(.system(size: 10, weight: .semibold)).monospacedDigit()
                    .frame(width: 36).minimumScaleFactor(0.5)
            }
            .widgetURL(URL(string: "bamgio://workout"))
            .keylineTint(phase?.isRest == true ? .orange : .mint)
        }
    }
}
