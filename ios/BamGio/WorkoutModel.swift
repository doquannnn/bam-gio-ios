import Foundation
import Observation
import SwiftUI
import UIKit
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

    /// Tiếng bíp. Công khai để màn hình cài đặt bật/tắt được.
    @ObservationIgnored let audio = AudioService()

    /// Widget khoá màn hình. Nó tự lọc, chỉ đẩy cập nhật khi có gì thật sự đổi.
    @ObservationIgnored private let live = LiveActivityController()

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
                // Mọi ngả đường đều đi qua `.change` — chạy, tạm dừng, bỏ qua,
                // đặt lại, xong — nên chỉ cần nối widget ở đúng một chỗ này.
                self.live.apply(s)
            case .phase(let phase, _):
                self.audio.phaseChange(phase.kind)
            case .countdown:
                self.audio.countdown()
            case .done:
                self.stopTicking()
                self.setRunning(false)
                self.audio.finished()
            }
        }

        // Đặt category ngay lúc mở app: mở app không được cắt nhạc đang phát.
        // Chỉ đặt category chứ không kích hoạt session nên an toàn.
        audio.applySession()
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
            audio.activate()
            engine.start()
            startTicking()
            setRunning(true)
        case .running:
            engine.pause()
            stopTicking()
            setRunning(false)
        case .done:
            audio.activate()
            engine.restart()
            startTicking()
            setRunning(true)
        }
    }

    func skip() {
        engine.skip()
    }

    func reset() {
        engine.reset()
        stopTicking()
        setRunning(false)
    }

    /// Bật/tắt hai thứ chỉ cần khi bộ đếm đang chạy. Cùng một vòng đời nên gom
    /// một chỗ — thiếu một trong hai là hỏng theo hai kiểu khác nhau.
    private func setRunning(_ on: Bool) {
        // Giữ màn hình sáng khi người ta đang nhìn.
        //
        // Một dòng. Bên PWA việc này ngốn 355 dòng `wake.js` + `wake-video.js`:
        // hai lớp chạy song song, watchdog 4 giây, lưới tua ngược, và một file
        // MP4 dài một tiếng — tất cả chỉ để lách chỗ Safari không cho.
        UIApplication.shared.isIdleTimerDisabled = on

        // Giữ tiến trình sống khi người ta KHÔNG nhìn (khoá máy, đút túi).
        // Không có nó thì iOS treo app giữa buổi và Live Activity đứng hình —
        // đã đo trên iPhone thật. Chi tiết ở `AudioService.startKeepAlive`.
        if on { audio.startKeepAlive() } else { audio.stopKeepAlive() }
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
