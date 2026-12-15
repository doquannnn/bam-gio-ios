import AppIntents
import SwiftUI

/// Store sống cùng tiến trình, không phụ thuộc view: khi app bị crash giữa buổi,
/// iOS 26+ mở lại app ở nền để khôi phục phiên HealthKit mà không dựng giao diện,
/// nên việc khôi phục phải chạy từ lúc launch chứ không đợi `.task` của view.
@MainActor
final class AppDelegate: NSObject, UIApplicationDelegate {
    let store: WorkoutStore = {
        #if DEBUG
        if WorkoutStore.isUITesting { return WorkoutStore(defaults: WorkoutStore.uiTestDefaults()) }
        #endif
        return WorkoutStore()
    }()

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        // StartWorkoutIntent (Siri) dùng chung store này qua `@Dependency`.
        AppDependencyManager.shared.add(dependency: self.store)
        Task { await store.restore() }
        return true
    }
}

@main
struct BamGioApp: App {
    @UIApplicationDelegateAdaptor private var appDelegate: AppDelegate
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView(store: appDelegate.store)
                // Design theo Fitness chỉ có bộ token tối: điều khiển hệ thống, bàn phím,
                // hộp thoại và Liquid Glass phải render ở giao diện tối.
                .preferredColorScheme(.dark)
                .onChange(of: scenePhase, initial: true) { _, phase in
                    Log.app.info("Scene phase \(String(describing: phase), privacy: .public)")
                    Task { await appDelegate.store.scenePhaseChanged(to: phase) }
                }
        }
    }
}

/// Nối WorkoutStore với hai màn hình. View không gọi HealthKit/ActivityKit trực tiếp.
struct ContentView: View {
    @ObservedObject var store: WorkoutStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        NavigationStack {
            Group {
                if let session = store.session {
                    WorkoutView(
                        session: session,
                        tickVolume: $store.countdownTickVolume,
                        notices: notices,
                        isBusy: store.updating,
                        savesWorkout: store.shouldSaveWorkout,
                        onTogglePause: { Task { await store.togglePause() } },
                        onSkip: { Task { await store.skip() } },
                        onEnd: { save in Task { await store.reset(saveToHealth: save) } },
                        onRestart: { Task { await store.reset(saveToHealth: true); await store.start() } },
                        onSettings: { Task { await store.reset(saveToHealth: true) } },
                        onFinished: { Task { await store.synchronize() } }
                    )
                } else {
                    SettingsView(
                        config: $store.config,
                        tickVolume: $store.countdownTickVolume,
                        keepScreenAwake: $store.keepScreenAwake,
                        saveToHealth: $store.saveToHealth,
                        notices: notices,
                        isBusy: store.updating,
                        onStart: { Task { await store.start() } }
                    )
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            // Chuyển Cài đặt ↔ Đang tập bằng lò xo; Giảm chuyển động thì đổi ngay.
            .animation(reduceMotion ? nil : BamMotion.glass, value: store.session == nil)
        }
        .tint(BamColor.action)
        #if DEBUG
        .overlay(alignment: .topLeading) {
            if WorkoutStore.isUITesting { debugProbe }
        }
        #endif
    }

    #if DEBUG
    /// Phần tử trợ năng ẩn cho BamGioUITests; chỉ có khi chạy với `-uiTesting`.
    private var debugProbe: some View {
        VStack(spacing: 0) {
            probe("debug.idleTimer", store.debugIdleTimerDisabled ? "on" : "off")
            probe("debug.bgPublishes", "\(store.debugBackgroundPublishes)")
            probe("debug.audioRestarts", "\(store.debugAudioRestarts)")
        }
        .allowsHitTesting(false)
    }

    private func probe(_ id: String, _ value: String) -> some View {
        Text(value)
            .font(.system(size: 1))
            .opacity(0.02)
            .frame(width: 2, height: 2)
            .accessibilityIdentifier(id)
            .accessibilityValue(value)
    }
    #endif

    private var notices: [WorkoutNotice] {
        [
            store.healthMessage.map { WorkoutNotice(message: $0, systemImage: "heart.text.clipboard") },
            store.audioMessage.map { WorkoutNotice(message: $0, systemImage: "speaker.slash") },
            store.activityMessage.map { WorkoutNotice(message: $0, systemImage: "info.circle") },
        ].compactMap { $0 }
    }
}
