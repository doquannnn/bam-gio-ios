import Foundation

/// Máy trạng thái của bộ đếm — KHÔNG đụng UI, KHÔNG tự chạy vòng lặp.
///
/// Đồng hồ được tiêm vào qua `Engine(now:)` nên test tua thời gian tuỳ ý.
/// Vòng lặp vẽ nằm ngoài (Timer bên phía app) và chỉ gọi `sync()`.
///
/// CÁCH TÍNH GIỜ — đừng đổi:
/// engine không cộng dồn từng tick. Nó giữ `baseMs` (đã tích luỹ) + `startTs`
/// (mốc now() lúc bấm chạy) rồi tính lại elapsed mỗi lần sync. Nhờ vậy khi màn
/// hình tắt hoặc app xuống nền — lúc Timer bị hệ điều hành bóp — quay lại vẫn
/// đúng giờ.

public enum Status: String, Sendable {
    case ready
    case running
    case paused
    case done
}

/// Còn bao nhiêu giây thì bắt đầu bíp đếm ngược.
public let countdownFrom = 3

/// Ảnh chụp trạng thái để màn hình vẽ.
public struct EngineSnapshot: Equatable, Sendable {
    public let status: Status
    /// Thời gian đã qua của cả buổi tập.
    public let elapsedMs: Int
    public let totalMs: Int
    /// -1 nếu lịch rỗng.
    public let phaseIndex: Int
    /// Pha đang chạy.
    public let phase: Phase?
    /// Pha kế tiếp, nil nếu đã là cuối.
    public let nextPhase: Phase?
    /// Còn lại của pha hiện tại.
    public let phaseRemainMs: Int
    /// Tỉ lệ còn lại của pha, 0…1.
    public let phaseFraction: Double
    public let totalRemainMs: Int
    /// Tỉ lệ đã qua của cả buổi, 0…1.
    public let totalFraction: Double
    public let cfg: Config?

    // MARK: mốc tuyệt đối — dành cho Live Activity / Dynamic Island
    //
    // Widget trên màn hình khoá KHÔNG được cập nhật mỗi giây: app bị treo lúc
    // khoá máy, và ActivityKit cũng bóp hạn mức cập nhật. Cách đúng là đưa
    // `phaseInterval` cho `Text(timerInterval:pauseTime:countsDown:)` rồi để
    // SwiftUI tự đếm — nó chạy trong tiến trình của hệ thống, app không đụng vào.
    //
    // Mấy mốc này BẤT BIẾN suốt một lần chạy (xem `Engine.originMs`), nên
    // ContentState của Live Activity chỉ đổi khi thật sự sang pha mới.

    /// Lúc pha hiện tại bắt đầu. nil nếu lịch rỗng.
    public let phaseStartDate: Date?
    /// Lúc pha hiện tại kết thúc. nil nếu lịch rỗng.
    public let phaseEndDate: Date?
    /// Lúc cả buổi tập bắt đầu.
    public let workoutStartDate: Date
    /// Lúc cả buổi tập kết thúc.
    public let workoutEndDate: Date
    /// Mốc để đóng băng đồng hồ: nil khi đang chạy, ngược lại là lúc dừng lại.
    /// Đưa thẳng vào tham số `pauseTime:`.
    public let pauseDate: Date?

    /// Khoảng thời gian của pha hiện tại, đưa thẳng vào `Text(timerInterval:)`.
    public var phaseInterval: ClosedRange<Date>? {
        guard let start = phaseStartDate, let end = phaseEndDate, start <= end else { return nil }
        return start...end
    }

    /// Khoảng thời gian của cả buổi tập.
    public var workoutInterval: ClosedRange<Date> {
        workoutStartDate...max(workoutStartDate, workoutEndDate)
    }
}

/// Sự kiện engine bắn ra.
public enum EngineEvent: Sendable {
    case change(EngineSnapshot)
    case phase(Phase, index: Int)
    case countdown(secondsLeft: Int, phase: Phase, index: Int)
    case done(EngineSnapshot)
}

/// Vé đăng ký lắng nghe. Gọi `cancel()` để thôi nhận sự kiện.
@MainActor
public final class Subscription {
    private var onCancel: (() -> Void)?
    init(onCancel: @escaping () -> Void) { self.onCancel = onCancel }
    public func cancel() {
        onCancel?()
        onCancel = nil
    }
}

@MainActor
public final class Engine {
    /// Đồng hồ, đơn vị mili giây. Mặc định là giờ treo tường: nó vẫn chạy
    /// trong lúc máy ngủ, đúng thứ một buổi tập cần.
    private let now: () -> Int

    private var schedule: Schedule = .empty
    private var status: Status = .ready
    /// ms đã tích luỹ ở những lần chạy trước.
    private var baseMs = 0
    /// mốc now() của lần chạy hiện tại; chỉ có nghĩa khi status == .running.
    private var startTs = 0
    private var elapsedMs = 0
    private var phaseIndex = -1
    /// khoá "chỉ số pha:giây còn lại" của tiếng bíp gần nhất, chặn bíp trùng.
    private var lastCountdownKey = ""
    /// Mốc quy chiếu: thời điểm buổi tập ĐÁNG LẼ đã bắt đầu nếu chạy liền một
    /// mạch, tức `now() - elapsed`. Trong suốt một lần chạy nó bằng
    /// `startTs - baseMs` — một hằng số — nên các Date sinh ra từ nó không hề
    /// nhảy giữa hai lần sync. Chỉ dịch đi khi người dùng chạy tiếp sau lúc
    /// tạm dừng, hoặc bỏ qua pha.
    private var originMs = 0

    private var nextListenerID = 0
    private var listeners: [Int: (EngineEvent) -> Void] = [:]

    public init(now: (() -> Int)? = nil) {
        self.now = now ?? { Int(Date().timeIntervalSince1970 * 1000) }
    }

    // MARK: - sự kiện

    /// Đăng ký lắng nghe. Giữ lấy `Subscription` trả về; gọi `cancel()` để huỷ.
    public func subscribe(_ handler: @escaping (EngineEvent) -> Void) -> Subscription {
        let id = nextListenerID
        nextListenerID += 1
        listeners[id] = handler
        return Subscription { [weak self] in self?.listeners[id] = nil }
    }

    private func emit(_ event: EngineEvent) {
        for handler in listeners.sorted(by: { $0.key < $1.key }).map(\.value) {
            handler(event)
        }
    }

    // MARK: - nội bộ

    /// Epoch mili giây → Date. Chỗ này là lý do `now` PHẢI trả epoch ms:
    /// tiêm đồng hồ đơn điệu (uptime) vào là mọi mốc Date sai hết.
    private func dateOf(_ ms: Int) -> Date {
        Date(timeIntervalSince1970: Double(ms) / 1000)
    }

    /// Thời gian trôi qua theo đồng hồ thực, chưa kẹp biên.
    private func rawElapsed() -> Int {
        status == .running ? baseMs + (now() - startTs) : baseMs
    }

    /// Đặt phaseIndex mới, bắn `.phase` nếu thực sự đổi.
    private func setPhaseIndex(_ i: Int, announce: Bool = true) {
        guard i != phaseIndex else { return }
        phaseIndex = i
        lastCountdownKey = ""
        if announce, let p = schedule.phase(at: i) {
            emit(.phase(p, index: i))
        }
    }

    private func finish() {
        baseMs = schedule.totalMs
        elapsedMs = schedule.totalMs
        status = .done
        phaseIndex = schedule.phases.count - 1
        lastCountdownKey = ""
        emit(.done(snapshot()))
        emit(.change(snapshot()))
    }

    // MARK: - công khai

    /// Nạp cài đặt mới và đưa engine về trạng thái sẵn sàng ở mốc 0.
    public func load(_ cfg: Config) {
        schedule = Schedule.build(cfg)
        baseMs = 0
        startTs = 0
        originMs = now()
        elapsedMs = 0
        phaseIndex = schedule.phases.isEmpty ? -1 : 0
        lastCountdownKey = ""
        status = .ready
        emit(.change(snapshot()))
    }

    /// Chạy từ trạng thái ready hoặc paused. Không làm gì nếu đang chạy/đã xong.
    public func start() {
        if status == .running || status == .done { return }
        if schedule.phases.isEmpty { return }
        let resuming = status == .paused
        startTs = now()
        // Chạy tiếp sau lúc tạm dừng thì trục thời gian dịch đi đúng bằng quãng
        // đã nghỉ. pause() và finish() KHÔNG đụng vào originMs: chúng chốt giờ
        // chứ không dịch trục.
        originMs = startTs - baseMs
        status = .running
        // Bắt đầu mới thì xoá khoá bíp. Tiếp tục giữa chừng thì KHÔNG: giây đang
        // đếm dở đã kêu rồi, xoá khoá là nó kêu thêm lần nữa ⇒ nghe thành 3-2-2-1.
        if !resuming { lastCountdownKey = "" }
        // Bắt đầu mới thì báo pha đầu tiên; tiếp tục sau khi tạm dừng thì không,
        // vì người dùng đang ở giữa pha đó rồi.
        if !resuming, let p = schedule.phase(at: phaseIndex) {
            emit(.phase(p, index: phaseIndex))
        }
        emit(.change(snapshot()))
    }

    /// Tạm dừng, chốt lại thời gian đã trôi.
    public func pause() {
        guard status == .running else { return }
        let raw = rawElapsed()
        // Bấm dừng đúng khe giữa hai nhịp vẽ, sau khi đã qua vạch đích: coi như xong.
        if schedule.totalMs > 0 && raw >= schedule.totalMs {
            finish()
            return
        }
        baseMs = min(raw, schedule.totalMs)
        elapsedMs = baseMs
        status = .paused
        // Chốt giờ thì phải chốt luôn pha. elapsed vừa nhảy tới mốc đồng hồ thực,
        // còn phaseIndex vẫn là của nhịp vẽ trước — mà sync() lại từ chối chạy khi
        // không running. Không đặt lại ở đây thì màn hình ĐÓNG BĂNG ở pha cũ suốt
        // lúc tạm dừng: sai nhãn pha, sai màu, sai Rep/Hiệp, số lớn hiện 0.
        setPhaseIndex(schedule.phaseIndex(at: baseMs), announce: false)
        emit(.change(snapshot()))
    }

    /// Về mốc 0, trạng thái ready, giữ nguyên lịch tập.
    public func reset() {
        baseMs = 0
        startTs = 0
        originMs = now()
        elapsedMs = 0
        phaseIndex = schedule.phases.isEmpty ? -1 : 0
        lastCountdownKey = ""
        status = .ready
        emit(.change(snapshot()))
    }

    /// Về mốc 0 rồi chạy lại ngay.
    public func restart() {
        reset()
        start()
    }

    /// Nhảy tới đầu pha kế tiếp. Nếu đang ở pha cuối thì kết thúc buổi tập.
    /// Không có tác dụng khi ready hoặc done.
    public func skip() {
        guard status == .running || status == .paused else { return }
        guard let cur = schedule.phase(at: currentIndex()) else { return }

        if cur.endMs >= schedule.totalMs {
            finish()
            return
        }
        baseMs = cur.endMs
        elapsedMs = cur.endMs
        startTs = now()
        originMs = startTs - baseMs
        setPhaseIndex(schedule.phaseIndex(at: cur.endMs))
        emit(.change(snapshot()))
    }

    /// Chỉ số pha theo đồng hồ thực ngay lúc này.
    public func currentIndex() -> Int {
        guard !schedule.phases.isEmpty else { return -1 }
        return schedule.phaseIndex(at: min(rawElapsed(), schedule.totalMs))
    }

    /// Đồng bộ lại theo đồng hồ thực và bắn sự kiện.
    /// Vòng lặp vẽ gọi hàm này; khi app quay lại từ nền cũng gọi hàm này.
    public func sync() {
        guard status == .running else { return }

        let raw = rawElapsed()
        if schedule.totalMs > 0 && raw >= schedule.totalMs {
            finish()
            return
        }
        elapsedMs = raw

        let idx = schedule.phaseIndex(at: raw)
        setPhaseIndex(idx)

        if let cur = schedule.phase(at: idx) {
            let secLeft = Int(ceil(Double(cur.endMs - raw) / 1000))
            if secLeft >= 1 && secLeft <= countdownFrom {
                let key = "\(idx):\(secLeft)"
                if key != lastCountdownKey {
                    lastCountdownKey = key
                    emit(.countdown(secondsLeft: secLeft, phase: cur, index: idx))
                }
            }
        }
        emit(.change(snapshot()))
    }

    /// Ảnh chụp trạng thái để màn hình vẽ.
    public func snapshot() -> EngineSnapshot {
        let idx = status == .done ? schedule.phases.count - 1 : phaseIndex
        let phase = schedule.phase(at: idx)
        let e = status == .done ? schedule.totalMs : elapsedMs
        let phaseRemainMs = phase.map { max(0, $0.endMs - e) } ?? 0
        return EngineSnapshot(
            status: status,
            elapsedMs: e,
            totalMs: schedule.totalMs,
            phaseIndex: idx,
            phase: phase,
            nextPhase: schedule.phase(at: idx + 1),
            phaseRemainMs: phaseRemainMs,
            phaseFraction: (phase?.durMs ?? 0) > 0
                ? Double(phaseRemainMs) / Double(phase!.durMs)
                : 0,
            totalRemainMs: max(0, schedule.totalMs - e),
            totalFraction: schedule.totalMs > 0
                ? min(1, Double(e) / Double(schedule.totalMs))
                : 0,
            cfg: schedule.cfg,
            phaseStartDate: phase.map { dateOf(originMs + $0.startMs) },
            phaseEndDate: phase.map { dateOf(originMs + $0.endMs) },
            workoutStartDate: dateOf(originMs),
            workoutEndDate: dateOf(originMs + schedule.totalMs),
            // Đang chạy thì để đồng hồ tự trôi; mọi trạng thái khác đều là
            // đứng yên, đóng băng đúng tại mốc đã trôi tới.
            pauseDate: status == .running ? nil : dateOf(originMs + e)
        )
    }

    /// Lịch tập hiện tại (chỉ đọc — dùng để vẽ thanh timeline).
    public func getSchedule() -> Schedule { schedule }
}
