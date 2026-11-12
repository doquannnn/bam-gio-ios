import ActivityKit
import SwiftUI
import WidgetKit

// Live Activity dùng cùng token với app (Shared/BamDesign.swift).
// Cả màn hình khoá và Dynamic Island đều nền tối như app: chữ trắng, nhấn bằng màu `main`
// của pha, số đếm SF Pro Rounded như số liệu của Fitness.

private struct PhaseCountdown: View {
    let state: WorkoutAttributes.ContentState
    let stale: Bool

    var body: some View {
        if state.finished {
            Text("Done!")
        } else if stale, state.pausedRemaining == nil {
            // Mốc kết thúc cả buổi vẫn đúng dù app chưa gửi pha mới: đếm tổng thời
            // gian còn lại để đồng hồ không đứng, thay vì đoán pha hiện tại.
            Text(timerInterval: state.start...max(state.start, state.end), countsDown: true)
        } else if state.phase == nil {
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
    /// Dynamic Island: tiêu đề chữ màu pha thay cho badge (không gian hẹp).
    var onIsland = false

    private var phase: WorkoutPhaseDisplay? { context.state.phase }
    private var stale: Bool { context.isStale && context.state.pausedRemaining == nil }
    private var kind: WorkoutPhaseKind { context.state.finished ? .work : phase?.kind ?? .work }
    private var accent: Color { kind.colors.main }
    private var primaryText: Color { BamColor.text }
    private var secondaryText: Color { BamColor.textSecondary }

    private var title: String {
        if context.state.finished { return "Done!" }
        if stale { return "Open app to update" }
        return phase?.kind.title ?? "Bấm Giờ"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: BamSpace.s2) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: BamSpace.s1) {
                    titleView
                    if stale {
                        Text("Total time left")
                            .bamFont(.small)
                            .foregroundStyle(secondaryText)
                            .lineLimit(1)
                    } else if let phase {
                        Text(phase.position)
                            .bamFont(.small)
                            .foregroundStyle(secondaryText)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    if context.state.pausedRemaining != nil {
                        Label("Paused", systemImage: "pause.fill")
                            .bamFont(.smallEmphasis)
                            .foregroundStyle(BamColor.link)
                    }
                }
                Spacer(minLength: BamSpace.s3)
                PhaseCountdown(state: context.state, stale: stale)
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(primaryText)
                    .frame(width: 112, alignment: .trailing)
                    .minimumScaleFactor(0.6)
                    .accessibilityLabel(stale ? "Total time left" : "Time left in phase")
            }
            WorkoutProgress(state: context.state)
                .tint(accent)
                .accessibilityLabel("Workout progress")
        }
    }

    @ViewBuilder private var titleView: some View {
        if onIsland || stale {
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
            LockScreenView(context: context)
                .activityBackgroundTint(BamColor.background)
                .activitySystemActionForegroundColor(BamColor.text)
                .widgetURL(URL(string: "bamgio://workout"))
        } dynamicIsland: { context in
            let stale = context.isStale && context.state.pausedRemaining == nil
            let phase = context.state.phase
            let accent = (phase?.kind ?? .work).colors.main
            return DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    PhaseSummary(context: context, onIsland: true).padding(.horizontal, BamSpace.s1)
                }
            } compactLeading: {
                CompactLeading(context: context, stale: stale)
                    .foregroundStyle(accent)
            } compactTrailing: {
                PhaseCountdown(state: context.state, stale: stale)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .monospacedDigit().frame(width: 48).minimumScaleFactor(0.7)
                    .foregroundStyle(.white)
            } minimal: {
                PhaseCountdown(state: context.state, stale: stale)
                    .font(.system(size: 10, weight: .bold, design: .rounded)).monospacedDigit()
                    .frame(width: 36).minimumScaleFactor(0.5)
                    .foregroundStyle(accent)
            }
            .widgetURL(URL(string: "bamgio://workout"))
            .keylineTint(accent)
        }
        // Smart Stack trên Apple Watch và CarPlay (iOS 18+) dùng bố cục nhỏ riêng.
        .supplementalActivityFamilies([.small])
    }
}

/// Màn hình khoá/StandBy dùng bố cục đầy đủ; Watch Smart Stack và CarPlay (`.small`)
/// chỉ còn tên pha, rep/hiệp và đồng hồ.
private struct LockScreenView: View {
    let context: ActivityViewContext<WorkoutAttributes>
    @Environment(\.activityFamily) private var family

    var body: some View {
        switch family {
        case .small:
            let stale = context.isStale && context.state.pausedRemaining == nil
            let kind = context.state.phase?.kind ?? .work
            VStack(alignment: .leading, spacing: 2) {
                Text(context.state.finished ? "Done!" : stale ? "Open app" : kind.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(kind.colors.main)
                    .lineLimit(1)
                PhaseCountdown(state: context.state, stale: stale)
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(BamColor.text)
                if !stale, !context.state.finished, let phase = context.state.phase {
                    Text(phase.position)
                        .font(.system(size: 11))
                        .foregroundStyle(BamColor.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(BamSpace.s2)
        default:
            PhaseSummary(context: context).padding(BamSpace.s4)
        }
    }
}

/// Island compact bên trái: biểu tượng pha + "R1 S2". iOS 27 hiện Island cả khi xoay
/// ngang, lúc đó bề ngang bị giới hạn nên chỉ giữ biểu tượng.
private struct CompactLeading: View {
    let context: ActivityViewContext<WorkoutAttributes>
    let stale: Bool

    private var phase: WorkoutPhaseDisplay? { context.state.phase }

    var body: some View {
        Group {
            if #available(iOS 27.0, *) {
                LimitedWidthReader { limited in content(showsText: !limited) }
            } else {
                content(showsText: true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(stale ? "Open app to update" : "\(phase?.kind.title ?? "") · \(phase?.position ?? "")")
    }

    private func content(showsText: Bool) -> some View {
        HStack(spacing: 3) {
            Image(systemName: context.state.pausedRemaining != nil ? "pause.fill"
                  : phase?.isRest == true ? "cup.and.saucer.fill" : "figure.strengthtraining.functional")
            if showsText {
                Text(stale ? "…" : phase?.compactPosition ?? "Work")
                    .font(.system(size: 10, weight: .semibold)).monospacedDigit()
            }
        }
    }
}

@available(iOS 27.0, *)
private struct LimitedWidthReader<Content: View>: View {
    @Environment(\.isDynamicIslandLimitedInWidth) private var limited
    @ViewBuilder var content: (Bool) -> Content

    var body: some View { content(limited) }
}
