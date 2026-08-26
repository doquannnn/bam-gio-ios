import SwiftUI
import BamGioCore

/// Màn hình đếm giờ. Chỉ vẽ — không giữ state buổi tập, đúng như `views/` bên PWA.
struct TimerScreen: View {
    let model: WorkoutModel
    @Environment(\.scenePhase) private var scenePhase

    private var snapshot: EngineSnapshot { model.snapshot }
    private var theme: PhaseTheme {
        snapshot.status == .done ? Theme.done : Theme.of(snapshot.phase)
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 24) {
                header
                ring
                footer
                controls
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
        }
        .animation(.easeOut(duration: 0.25), value: snapshot.phaseIndex)
        .onChange(of: scenePhase) { _, phase in
            // Quay lại từ nền thì tính lại giờ ngay. Engine tính từ đồng hồ
            // thực nên dù bị treo bao lâu, một lần sync là đúng lại.
            if phase == .active { model.resync() }
        }
    }

    // MARK: - các mảnh

    private var header: some View {
        VStack(spacing: 6) {
            Text(theme.label)
                .font(.system(size: 15, weight: .bold))
                .tracking(3)
                .foregroundStyle(theme.color)
                .accessibilityIdentifier("phaseLabel")
            if !theme.sub.isEmpty {
                Text(theme.sub)
                    .font(.system(size: 15))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var ring: some View {
        ZStack {
            Circle()
                .stroke(theme.dim, lineWidth: 16)
            Circle()
                .trim(from: 0, to: snapshot.phaseFraction)
                .stroke(theme.color, style: StrokeStyle(lineWidth: 16, lineCap: .round))
                .rotationEffect(.degrees(-90))

            if snapshot.status == .done {
                Image(systemName: "trophy.fill")
                    .font(.system(size: 64))
                    .foregroundStyle(theme.color)
                    .accessibilityIdentifier("doneIcon")
            } else {
                Text(fmtRemainMs(snapshot.phaseRemainMs))
                    .font(.system(size: 76, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .contentTransition(.numericText(countsDown: true))
                    .accessibilityIdentifier("bigNumber")
            }
        }
        .frame(maxWidth: 320)
        .aspectRatio(1, contentMode: .fit)
    }

    private var footer: some View {
        VStack(spacing: 10) {
            Text(describeRepSet(snapshot.phase, snapshot.nextPhase, snapshot.cfg))
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
                .accessibilityIdentifier("repSet")

            Text("Tiếp theo: \(describeNext(snapshot.nextPhase))")
                .font(.system(size: 14))
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("nextPhase")

            ProgressView(value: snapshot.totalFraction)
                .tint(theme.color)

            Text("Còn lại cả buổi: \(fmtRemainMs(snapshot.totalRemainMs))")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
    }

    private var controls: some View {
        VStack(spacing: 12) {
            Button(action: model.primaryAction) {
                Text(model.primaryLabel)
                    .font(.system(size: 19, weight: .bold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(theme.color, in: .rect(cornerRadius: 16))
                    .foregroundStyle(.black)
            }
            .accessibilityIdentifier("primaryButton")

            HStack(spacing: 12) {
                Button(action: model.skip) {
                    // .frame phải nằm trên NHÃN, không phải trên Button: kiểu
                    // .bordered vẽ nền ôm sát nhãn, đặt ngoài thì nút vẫn co lại.
                    Text("Bỏ qua").frame(maxWidth: .infinity)
                }
                .accessibilityIdentifier("skipButton")
                .disabled(snapshot.status == .ready || snapshot.status == .done)

                Button(action: model.reset) {
                    Text("Đặt lại").frame(maxWidth: .infinity)
                }
                .accessibilityIdentifier("resetButton")
                .disabled(snapshot.status == .ready)
            }
            .font(.system(size: 16, weight: .semibold))
            .buttonStyle(.bordered)
            .controlSize(.large)
            .tint(.white)
        }
    }
}

#Preview {
    TimerScreen(model: WorkoutModel())
        .preferredColorScheme(.dark)
}
