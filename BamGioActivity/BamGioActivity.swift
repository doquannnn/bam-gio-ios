import ActivityKit
import SwiftUI
import WidgetKit

struct RemainingTime: View {
    let state: WorkoutAttributes.ContentState
    var body: some View {
        if state.finished {
            Text("Xong!")
        } else if let remaining = state.pausedRemaining {
            Text(workoutTime(remaining))
        } else {
            // This system-rendered timer continues without app/widget execution.
            Text(timerInterval: state.start...max(state.start, state.end), countsDown: true)
                .monospacedDigit()
        }
    }
}

@main
struct BamGioActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutAttributes.self) { context in
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Bấm Giờ", systemImage: "figure.strengthtraining.functional")
                        .font(.headline)
                    Spacer()
                    Text(context.state.pausedRemaining == nil ? "Còn lại toàn buổi" : "Tạm dừng")
                        .font(.caption)
                }
                HStack(alignment: .firstTextBaseline) {
                    RemainingTime(state: context.state).font(.system(size: 36, weight: .bold, design: .rounded))
                    Spacer()
                    Text(context.attributes.structure).font(.caption)
                }
                if context.state.pausedRemaining == nil && !context.state.finished {
                    ProgressView(timerInterval: context.state.start...max(context.state.start, context.state.end), countsDown: false)
                        .tint(.mint)
                }
            }
            .padding(16)
            .activityBackgroundTint(Color(red: 0.06, green: 0.12, blue: 0.14))
            .activitySystemActionForegroundColor(.white)
            .foregroundStyle(.white)
            .widgetURL(URL(string: "bamgio://workout"))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label("Bấm Giờ", systemImage: "figure.strengthtraining.functional")
                        .foregroundStyle(.mint)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(context.state.pausedRemaining == nil ? "Toàn buổi" : "Tạm dừng")
                        .font(.caption)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        Text(context.attributes.structure).font(.caption)
                        Spacer()
                        RemainingTime(state: context.state).font(.title2.bold())
                    }
                }
            } compactLeading: {
                Image(systemName: context.state.pausedRemaining == nil ? "timer" : "pause.fill")
                    .foregroundStyle(.mint)
            } compactTrailing: {
                RemainingTime(state: context.state).font(.caption).frame(maxWidth: 70)
            } minimal: {
                Image(systemName: context.state.pausedRemaining == nil ? "timer" : "pause.fill")
                    .foregroundStyle(.mint)
            }
            .widgetURL(URL(string: "bamgio://workout"))
            .keylineTint(.mint)
        }
    }
}
