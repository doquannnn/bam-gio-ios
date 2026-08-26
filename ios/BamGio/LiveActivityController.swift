// `@preconcurrency`: `Activity` là class thường, KHÔNG Sendable, mà `update`
// và `end` lại là hàm async nonisolated — nên gọi chúng từ MainActor bị Swift 6
// coi là "sending" một giá trị không an toàn. ActivityKit an toàn nhiều luồng,
// chỉ là chưa gắn nhãn; đây là chỗ duy nhất trong app phải nới, và nới đúng
// một module.
@preconcurrency import ActivityKit
import BamGioCore
import Foundation

/// Cầu nối giữa `EngineSnapshot` và widget khoá màn hình.
///
/// Toàn bộ chính sách "khi nào được đẩy cập nhật" nằm ở đây, một chỗ duy nhất:
/// dựng ContentState từ ảnh chụp rồi CHỈ đẩy khi nó thật sự khác lần trước.
/// Vì mọi mốc `Date` trong ContentState đều bất biến suốt một lần chạy (xem
/// `Engine.originMs`), phép so sánh này im lặng suốt cả pha dù `apply` được gọi
/// 10 lần mỗi giây — và bật lên đúng lúc chuyển pha, tạm dừng, chạy tiếp, bỏ qua.
///
/// Đó là lưới an toàn cho hạn mức cập nhật của ActivityKit. Đừng gỡ nó ra rồi
/// gọi `update` thẳng từ chỗ khác.
@MainActor
final class LiveActivityController {
    /// Cúp nằm lại trên màn hình khoá bao lâu sau khi xong buổi tập.
    private static let doneLinger: TimeInterval = 60

    private var activity: Activity<WorkoutAttributes>?
    private var lastState: WorkoutAttributes.ContentState?
    /// Đã gọi `end` nhưng widget còn nằm chờ tự tan.
    private var isFinished = false
    /// Nối đuôi các lệnh bất đồng bộ, để hai lần đẩy sát nhau không đảo thứ tự.
    private var queue: Task<Void, Never>?

    init() {
        // App vừa khởi động lại (bị kill giữa buổi tập, hoặc khởi động lại máy)
        // mà widget cũ còn treo trên màn hình khoá: dẹp. Buổi tập không sống sót
        // qua lần khởi động — engine luôn bắt đầu ở `ready` — nên widget cũng
        // không được phép. Không dọn thì cái widget mồ côi đó đứng nguyên hàng
        // giờ, đếm ngược một buổi tập không còn tồn tại.
        for orphan in Activity<WorkoutAttributes>.activities {
            serial { await orphan.end(nil, dismissalPolicy: .immediate) }
        }
    }

    /// Đối chiếu widget với trạng thái mới nhất của engine.
    func apply(_ snapshot: EngineSnapshot) {
        // Chưa bắt đầu (hoặc vừa đặt lại) thì không có gì để hiện.
        guard snapshot.status != .ready, let state = Self.state(from: snapshot) else {
            end()
            return
        }
        guard state != lastState else { return }

        // Buổi tập trước còn đang nằm chờ tự tan: dẹp hẳn rồi mới xin cái mới,
        // không thì màn hình khoá hiện hai widget chồng nhau.
        if isFinished { end() }
        lastState = state

        let content = ActivityContent(
            state: state,
            // Hết pha mà app không kịp đẩy cập nhật thì hệ thống làm mờ widget,
            // hơn là để nó đứng ở 0:00 và nói dối.
            staleDate: snapshot.status == .running ? state.phaseEnd : nil
        )

        if snapshot.status == .done {
            // Không có widget nào đang chạy thì thôi — đừng dựng widget mới chỉ
            // để báo đã xong.
            guard let activity else { return }
            isFinished = true
            let until = Date.now.addingTimeInterval(Self.doneLinger)
            serial { await activity.end(content, dismissalPolicy: .after(until)) }
            return
        }

        if let activity {
            serial { await activity.update(content) }
        } else {
            request(content)
        }
    }

    /// Gỡ widget ngay lập tức.
    func end() {
        lastState = nil
        isFinished = false
        guard let activity else { return }
        self.activity = nil
        serial { await activity.end(nil, dismissalPolicy: .immediate) }
    }

    // MARK: - nội bộ

    private func request(_ content: ActivityContent<WorkoutAttributes.ContentState>) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        do {
            activity = try Activity.request(
                attributes: WorkoutAttributes(),
                content: content,
                pushType: nil
            )
        } catch {
            // Người dùng tắt Live Activity trong Cài đặt, hoặc hệ thống từ chối
            // (xin lúc app đang ở nền chẳng hạn). Buổi tập chạy y nguyên, chỉ là
            // không có widget. `lastState` cố tình GIỮ NGUYÊN: nhờ vậy lần thử
            // lại rơi vào lúc đổi pha chứ không phải mỗi nhịp vẽ.
            activity = nil
        }
    }

    /// Chạy nối đuôi. `update` là `async`, mà tạm dừng rồi chạy tiếp ngay có thể
    /// sinh hai lệnh sát nhau — không xếp hàng thì chúng về đích sai thứ tự và
    /// widget kẹt ở trạng thái cũ.
    ///
    /// Đóng gói KHÔNG đánh dấu `@Sendable`: `Activity` không phải Sendable, mà
    /// cả lớp này đã ở trên MainActor rồi — để closure kế thừa isolation là hợp
    /// lệ, còn thêm `@Sendable` vào mới là thứ làm trình biên dịch đỏ.
    private func serial(_ work: @escaping @MainActor () async -> Void) {
        let previous = queue
        queue = Task { @MainActor in
            await previous?.value
            await work()
        }
    }

    /// Dựng ContentState từ ảnh chụp. nil khi lịch rỗng.
    private static func state(from s: EngineSnapshot) -> WorkoutAttributes.ContentState? {
        guard let start = s.phaseStartDate, let end = s.phaseEndDate else { return nil }
        let done = s.status == .done
        let theme = done ? Theme.done : Theme.of(s.phase)
        return WorkoutAttributes.ContentState(
            phaseStart: start,
            phaseEnd: end,
            pausedAt: s.pauseDate,
            label: theme.label,
            sub: theme.sub,
            repSet: describeRepSet(s.phase, s.nextPhase, s.cfg),
            next: describeNext(s.nextPhase),
            colorHex: theme.hex,
            icon: theme.icon,
            isDone: done
        )
    }
}
