import ActivityKit
import SwiftUI
import WidgetKit

// Live Activity dùng cùng token với app (Shared/BamDesign.swift).
// Màn hình khoá: nền sáng, màu `main` của pha. Dynamic Island luôn nền đen: dùng màu `soft`.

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
    /// Dynamic Island có nền đen cố định nên đổi sang màu `soft` và chữ trắng.
    var onDark = false

    private var phase: WorkoutPhaseDisplay? { context.state.phase }
    private var stale: Bool { context.isStale && context.state.pausedRemaining == nil }
    private var kind: WorkoutPhaseKind { context.state.finished ? .work : phase?.kind ?? .work }
    private var accent: Color { onDark ? kind.colors.soft : kind.colors.main }
    private var primaryText: Color { onDark ? .white : BamColor.text }
    private var secondaryText: Color { onDark ? .white.opacity(0.75) : BamColor.textSecondary }

    private var title: String {
        if context.state.finished { return "Hoàn thành!" }
        if stale { return "Mở app để cập nhật" }
        return phase?.kind.title ?? "Bấm Giờ"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: BamSpace.s2) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: BamSpace.s1) {
                    titleView
                    if !stale, let phase {
                        Text(phase.position)
                            .bamFont(.small)
                            .foregroundStyle(secondaryText)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    if context.state.pausedRemaining != nil {
                        Label("Tạm dừng", systemImage: "pause.fill")
                            .bamFont(.smallEmphasis)
                            .foregroundStyle(onDark ? .white : BamColor.action)
                    }
                }
                Spacer(minLength: BamSpace.s3)
                PhaseCountdown(state: context.state, stale: stale)
                    .font(.system(size: 34, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(primaryText)
                    .frame(width: 112, alignment: .trailing)
                    .minimumScaleFactor(0.6)
                    .accessibilityLabel("Thời gian còn lại của pha")
            }
            WorkoutProgress(state: context.state)
                .tint(accent)
                .accessibilityLabel("Tiến độ toàn buổi")
        }
    }

    @ViewBuilder private var titleView: some View {
        if onDark || stale {
            Text(title).bamFont(.fieldLabel).foregroundStyle(stale ? primaryText : accent)
        } else {
            // Màn hình khoá dùng đúng badge pha của app.
            Text(title)
                .bamFont(.badge)
                .foregroundStyle(kind.colors.main)
                .padding(.horizontal, 10)
                .padding(.vertical, BamSpace.s1)
                .background(kind.colors.soft, in: Capsule())
        }
    }
}

@main
struct BamGioActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutAttributes.self) { context in
            PhaseSummary(context: context)
                .padding(BamSpace.s4)
                .activityBackgroundTint(BamColor.background)
                .activitySystemActionForegroundColor(BamColor.text)
                .widgetURL(URL(string: "bamgio://workout"))
        } dynamicIsland: { context in
            let stale = context.isStale && context.state.pausedRemaining == nil
            let phase = context.state.phase
            let accent = (phase?.kind ?? .work).colors.soft
            return DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    PhaseSummary(context: context, onDark: true).padding(.horizontal, BamSpace.s1)
                }
            } compactLeading: {
                HStack(spacing: 3) {
                    Image(systemName: context.state.pausedRemaining != nil ? "pause.fill"
                          : phase?.isRest == true ? "cup.and.saucer.fill" : "figure.strengthtraining.functional")
                    Text(stale ? "…" : phase?.compactPosition ?? "Tập")
                        .font(.system(size: 10, weight: .semibold)).monospacedDigit()
                }
                .foregroundStyle(accent)
                .accessibilityLabel(stale ? "Mở app để cập nhật" : "\(phase?.kind.title ?? "") · \(phase?.position ?? "")")
            } compactTrailing: {
                PhaseCountdown(state: context.state, stale: stale)
                    .font(.system(size: 13, weight: .semibold))
                    .monospacedDigit().frame(width: 48).minimumScaleFactor(0.7)
                    .foregroundStyle(.white)
            } minimal: {
                PhaseCountdown(state: context.state, stale: stale)
                    .font(.system(size: 10, weight: .semibold)).monospacedDigit()
                    .frame(width: 36).minimumScaleFactor(0.5)
                    .foregroundStyle(accent)
            }
            .widgetURL(URL(string: "bamgio://workout"))
            .keylineTint(accent)
        }
    }
}
