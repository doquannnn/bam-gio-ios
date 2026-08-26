import Foundation
import Observation
import SwiftUI
import BamGioCore

/// Nối `Engine` (thuần, không UI) với SwiftUI.
///
/// Engine KHÔNG tự chạy vòng lặp — nó chỉ tính lại giờ mỗi lần `sync()`. Vòng
/// lặp vẽ nằm ở đây, và nó chỉ là chuyện vẽ: nhịp có bị hệ điều hành bóp hay
/// không cũng không ảnh hưởng tới độ chính xác của đồng hồ.
@MainActor
@Observable
final class WorkoutModel {
    /// Ảnh chụp mới nhất để màn hình vẽ.
    private(set) var snapshot: EngineSnapshot

    /// Cài đặt buổi tập. Đổi là nạp lại lịch và về mốc 0.
    var config: Config {
        didSet {
            guard config != oldValue else { return }
            engine.load(config)
        }
    }

    @ObservationIgnored private let engine: Engine
    @ObservationIgnored private var ticker: Task<Void, Never>?
    @ObservationIgnored private var subscription: Subscription?

    /// Nhịp vẽ. 100ms là đủ mượt cho vòng tròn mà không tốn pin vô ích.
    private static let tickInterval: TimeInterval = 0.1

    init(config: Config = .defaults) {
        let engine = Engine()
        self.engine = engine
        self.config = config
        engine.load(config)
        self.snapshot = engine.snapshot()

        subscription = engine.subscribe { [weak self] event in
            guard let self else { return }
            switch event {
            case .change(let s):
                self.snapshot = s
            case .done:
                self.stopTicking()
            case .phase, .countdown:
                // Chỗ này sẽ nối vào âm thanh ở bước sau.
                break
            }
        }
    }

    deinit {
        ticker?.cancel()
    }

    // MARK: - điều khiển

    var isRunning: Bool { snapshot.status == .running }

    /// Nhãn nút lớn, theo đúng trạng thái hiện tại.
    var primaryLabel: String {
        switch snapshot.status {
        case .ready: "Bắt đầu"
        case .running: "Tạm dừng"
        case .paused: "Tiếp tục"
        case .done: "Tập lại"
        }
    }

    func primaryAction() {
        switch snapshot.status {
        case .ready, .paused:
            engine.start()
            startTicking()
        case .running:
            engine.pause()
            stopTicking()
        case .done:
            engine.restart()
            startTicking()
        }
    }

    func skip() {
        engine.skip()
    }

    func reset() {
        engine.reset()
        stopTicking()
    }

    /// App quay lại từ nền: tính lại giờ NGAY, đừng đợi nhịp vẽ kế tiếp.
    func resync() {
        engine.sync()
        if isRunning { startTicking() }
    }

    // MARK: - vòng lặp vẽ

    private func startTicking() {
        guard ticker == nil else { return }
        // Task tạo trong ngữ cảnh @MainActor nên thân nó cũng chạy trên MainActor.
        // Nhịp có trôi hay bị bóp cũng không sao: sync() tính lại từ đồng hồ
        // thực chứ không cộng dồn, nên đây thuần tuý là nhịp VẼ.
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(Self.tickInterval))
                guard let self, !Task.isCancelled else { return }
                self.engine.sync()
            }
        }
    }

    private func stopTicking() {
        ticker?.cancel()
        ticker = nil
    }
}
