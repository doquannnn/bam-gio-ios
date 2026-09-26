import SwiftUI

@main
struct BamGioApp: App {
    @StateObject private var store = WorkoutStore()
    @Environment(\.scenePhase) private var scenePhase
    var body: some Scene {
        WindowGroup {
            ContentView(store: store)
                .preferredColorScheme(.dark)
                .task { await store.restore() }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { Task { await store.restore() } }
                }
        }
    }
}

struct ContentView: View {
    @ObservedObject var store: WorkoutStore
    @State private var confirmStop = false
    private let accent = Color.mint

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    if let session = store.session {
                        TimelineView(.periodic(from: .now, by: 0.25)) { timeline in
                            workout(session, at: timeline.date)
                                .task(id: session.remaining(at: timeline.date) <= 0) {
                                    if session.remaining(at: timeline.date) <= 0 { await store.synchronize() }
                                }
                        }
                    } else {
                        settings
                    }
                    if let message = store.healthMessage {
                        Label(message, systemImage: "heart.text.clipboard")
                            .font(.footnote).foregroundStyle(.orange)
                    }
                    if let message = store.audioMessage {
                        Label(message, systemImage: "speaker.slash")
                            .font(.footnote).foregroundStyle(.orange)
                    }
                    if let message = store.activityMessage {
                        Label(message, systemImage: "info.circle")
                            .font(.footnote).foregroundStyle(.orange)
                    }
                    Label("Theo dõi rep, hiệp và thời gian từng pha ngay trên màn hình khoá.", systemImage: "lock.iphone")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .padding(24)
            }
            .background(Color(red: 0.035, green: 0.065, blue: 0.08))
            .navigationTitle("Bấm Giờ")
            .tint(accent)
            .confirmationDialog("Kết thúc buổi tập này?", isPresented: $confirmStop, titleVisibility: .visible) {
                Button("Kết thúc và lưu buổi tập", role: .destructive) { Task { await store.reset() } }
            }
        }
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 22) {
            Text("Sẵn sàng tập luyện?").font(.largeTitle.bold())
            Text("Cài đặt buổi tập").foregroundStyle(.secondary)
            Text("Buổi tập được lưu vào Sức khoẻ dưới dạng tập thể lực. App chỉ xin quyền ghi Buổi tập, không đọc nhịp tim hay lịch sử sức khoẻ.")
                .font(.footnote).foregroundStyle(.secondary)
            setting("Số rep", value: $store.config.reps, range: 1...99)
            setting("Hiệp mỗi rep", value: $store.config.sets, range: 1...99)
            setting("Tập (giây)", value: $store.config.work, range: 1...3599)
            setting("Nghỉ giữa hiệp (giây)", value: $store.config.restSet, range: 0...3599)
            setting("Nghỉ giữa rep (giây)", value: $store.config.restRep, range: 0...3599)
            setting("Chuẩn bị (giây)", value: $store.config.prep, range: 0...300)
            countdownVolumeControl
            HStack {
                Text("Tổng thời gian")
                Spacer()
                Text(workoutTime(store.config.phases.last?.end ?? 0)).monospacedDigit().bold()
            }
            Button { Task { await store.start() } } label: {
                Label("Bắt đầu tập", systemImage: "play.fill").frame(maxWidth: .infinity).padding(10)
            }
            .buttonStyle(.borderedProminent).disabled(store.updating)
        }
    }

    private func setting(_ title: String, value: Binding<Int>, range: ClosedRange<Int>) -> some View {
        Stepper(value: value, in: range) {
            HStack {
                Text(title)
                Spacer()
                Text("\(value.wrappedValue)").monospacedDigit().foregroundStyle(accent)
            }
        }
        .accessibilityValue("\(value.wrappedValue)")
    }

    private func workout(_ session: WorkoutSession, at now: Date) -> some View {
        let phase = session.phase(at: now)
        let done = phase == nil
        let paused = session.startedAt == nil
        return VStack(spacing: 24) {
            Text(done ? "Hoàn thành!" : paused ? "Tạm dừng" : phase!.title)
                .font(.largeTitle.bold())
            if let phase {
                Text("Rep \(phase.rep)/\(session.config.reps) · Hiệp \(phase.set)/\(session.config.sets)")
                    .foregroundStyle(.secondary)
            }
            ZStack {
                Circle().stroke(accent.opacity(0.15), lineWidth: 12)
                Circle().trim(from: 0, to: done ? 1 : session.elapsed(at: now) / session.total)
                    .stroke(accent, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 8) {
                    if done {
                        Image(systemName: "trophy.fill").font(.system(size: 64)).foregroundStyle(accent)
                    } else {
                        Text(workoutTime((phase?.end ?? 0) - session.elapsed(at: now)))
                            .font(.system(size: 60, weight: .bold, design: .rounded))
                            .minimumScaleFactor(0.5).monospacedDigit()
                        Text("Còn lại trong pha").font(.caption).foregroundStyle(.secondary)
                    }
                }.padding(24)
            }.frame(maxWidth: 300).aspectRatio(1, contentMode: .fit)
            Text("Toàn buổi còn \(workoutTime(session.remaining(at: now)))")
                .monospacedDigit().foregroundStyle(.secondary)
            if !done {
                Button { Task { await store.togglePause() } } label: {
                    Label(paused ? "Tiếp tục" : "Tạm dừng", systemImage: paused ? "play.fill" : "pause.fill")
                        .frame(maxWidth: .infinity).padding(10)
                }.buttonStyle(.borderedProminent)
                Button("Bỏ qua pha") { Task { await store.skip() } }.buttonStyle(.bordered)
                countdownVolumeControl
                Button("Kết thúc", role: .destructive) { confirmStop = true }
            } else {
                Button("Buổi tập mới") { Task { await store.reset() } }.buttonStyle(.borderedProminent)
            }
        }.disabled(store.updating)
    }

    private var countdownVolumeControl: some View {
        HStack(spacing: 12) {
            Image(systemName: store.countdownTickVolume > 0 ? "speaker.wave.2.fill" : "speaker.slash.fill")
                .foregroundStyle(store.countdownTickVolume > 0 ? accent : .secondary)
                .frame(width: 22)
            Text("Tích cuối pha")
            Slider(value: $store.countdownTickVolume, in: 0...1, step: 0.05)
                .tint(accent)
                .frame(maxWidth: 120)
                .accessibilityLabel("Âm lượng tiếng tích cuối pha")
                .accessibilityValue("\(Int(store.countdownTickVolume * 100)) phần trăm")
        }
    }
}
