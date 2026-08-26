import ActivityKit
import SwiftUI
import WidgetKit

/// Widget khoá màn hình + Dynamic Island cho buổi tập đang chạy.
///
/// LUẬT SỐNG CÒN: con số đếm ngược ở đây do `Text(timerInterval:)` vẽ, tức là
/// hệ thống tự đếm từ hai mốc `Date` tuyệt đối trong ContentState. App KHÔNG
/// đẩy cập nhật mỗi giây — nó bị treo lúc khoá máy và ActivityKit cũng bóp hạn
/// mức. Nếu thấy mình sắp thêm một trường "số giây còn lại" thì dừng lại và đọc
/// `WorkoutActivityAttributes.swift`.
struct WorkoutLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutAttributes.self) { context in
            LockScreenView(state: context.state)
                .activityBackgroundTint(.black.opacity(0.6))
                .activitySystemActionForegroundColor(Color(hex: context.state.colorHex))
        } dynamicIsland: { context in
            let s = context.state
            let tint = Color(hex: s.colorHex)

            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(s.label)
                            .font(.caption.bold())
                            .tracking(2)
                            .foregroundStyle(tint)
                        if !s.sub.isEmpty {
                            Text(s.sub)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(s.repSet)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack(alignment: .firstTextBaseline) {
                        bigClock(s, size: 40)
                        Spacer()
                        Text(statusLine(s))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 4)
                }
            } compactLeading: {
                Image(systemName: icon(s))
                    .foregroundStyle(tint)
            } compactTrailing: {
                // KHÔNG đặt .frame cứng ở đây. Vùng này rất hẹp; xin rộng hơn
                // mức hệ thống cho là cả khoang bị bỏ trống, không phải chỉ co chữ.
                clock(s)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(tint)
            } minimal: {
                // Vùng minimal chỉ đủ một biểu tượng — nhét số vào là bị cắt.
                Image(systemName: icon(s))
                    .foregroundStyle(tint)
            }
            .keylineTint(tint)
        }
    }
}

// MARK: - màn hình khoá

private struct LockScreenView: View {
    let state: WorkoutAttributes.ContentState

    private var tint: Color { Color(hex: state.colorHex) }

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon(state))
                .font(.system(size: 26))
                .foregroundStyle(tint)
                .frame(width: 34)

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(state.label)
                        .font(.caption.bold())
                        .tracking(2)
                        .foregroundStyle(tint)
                    Spacer()
                    Text(state.repSet)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                HStack(alignment: .firstTextBaseline) {
                    bigClock(state, size: 42)
                    Spacer()
                    Text(statusLine(state))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

// MARK: - mảnh dùng chung

/// Đồng hồ đếm ngược. Hệ thống tự vẽ từ mốc tuyệt đối; `pauseTime` đóng băng nó
/// tại chỗ khi người tập bấm tạm dừng.
private func clock(_ s: WorkoutAttributes.ContentState) -> Text {
    guard !s.isDone, s.phaseStart <= s.phaseEnd else { return Text("Xong!") }
    return Text(
        timerInterval: s.phaseStart...s.phaseEnd,
        pauseTime: s.pausedAt,
        countsDown: true,
        showsHours: false
    )
}

private func bigClock(_ s: WorkoutAttributes.ContentState, size: CGFloat) -> some View {
    clock(s)
        .font(.system(size: size, weight: .bold, design: .rounded))
        .monospacedDigit()
        .foregroundStyle(.white)
}

/// Biểu tượng: tạm dừng thì báo tạm dừng, còn lại theo pha.
private func icon(_ s: WorkoutAttributes.ContentState) -> String {
    s.pausedAt != nil && !s.isDone ? "pause.fill" : s.icon
}

/// Dòng phụ bên phải số lớn. Xong buổi thì để trống — nhãn "HOÀN THÀNH" và
/// cái cúp đã nói hết rồi, giống hệt màn hình chính của app.
private func statusLine(_ s: WorkoutAttributes.ContentState) -> String {
    if s.isDone { return "" }
    if s.pausedAt != nil { return "Đang tạm dừng" }
    return "Tiếp theo: \(s.next)"
}
