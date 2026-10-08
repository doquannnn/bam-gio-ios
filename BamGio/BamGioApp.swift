import SwiftUI

@main
struct BamGioApp: App {
    @StateObject private var store = WorkoutStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView(store: store)
                // Design chỉ có bộ token sáng; giữ giao diện sáng cho tới khi có token tối.
                .preferredColorScheme(.light)
                .task { await store.restore() }
                .onChange(of: scenePhase) { _, phase in
                    Log.app.info("Scene phase \(String(describing: phase), privacy: .public)")
                    if phase == .active { Task { await store.restore() } }
                }
        }
    }
}

/// Nối WorkoutStore với hai màn hình. View không gọi HealthKit/ActivityKit trực tiếp.
struct ContentView: View {
    @ObservedObject var store: WorkoutStore

    var body: some View {
        NavigationStack {
            Group {
                if let session = store.session {
                    WorkoutView(
                        session: session,
                        tickVolume: $store.countdownTickVolume,
                        notices: notices,
                        isBusy: store.updating,
                        onTogglePause: { Task { await store.togglePause() } },
                        onSkip: { Task { await store.skip() } },
                        onEnd: { Task { await store.reset() } },
                        onRestart: { Task { await store.reset(); await store.start() } },
                        onSettings: { Task { await store.reset() } },
                        onFinished: { Task { await store.synchronize() } }
                    )
                } else {
                    SettingsView(
                        config: $store.config,
                        tickVolume: $store.countdownTickVolume,
                        notices: notices,
                        isBusy: store.updating,
                        onStart: { Task { await store.start() } }
                    )
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
        .tint(BamColor.action)
    }

    private var notices: [WorkoutNotice] {
        [
            store.healthMessage.map { WorkoutNotice(message: $0, systemImage: "heart.text.clipboard") },
            store.audioMessage.map { WorkoutNotice(message: $0, systemImage: "speaker.slash") },
            store.activityMessage.map { WorkoutNotice(message: $0, systemImage: "info.circle") },
        ].compactMap { $0 }
    }
}
