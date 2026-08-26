import ActivityKit
import Foundation

/// Hợp đồng dữ liệu giữa app và widget khoá màn hình. File này nằm trong
/// `BamGioShared/`, biên dịch vào CẢ HAI target — sửa một bên là bên kia thấy.
///
/// ĐỌC TRƯỚC KHI THÊM TRƯỜNG: ở đây chỉ có mốc thời gian TUYỆT ĐỐI và chuỗi
/// tĩnh, đó là chủ ý. Widget KHÔNG được cập nhật mỗi giây — lúc khoá máy app bị
/// treo nên không gọi được, và ActivityKit cũng bóp hạn mức cập nhật. Con số
/// đếm ngược do `Text(timerInterval:pauseTime:countsDown:)` tự vẽ trong tiến
/// trình của hệ thống.
///
/// Nên app chỉ đẩy ContentState mới khi có thứ mà đồng hồ tự đếm KHÔNG biết:
/// đổi pha, đổi màu, đổi số Rep/Hiệp, tạm dừng, chạy tiếp, bỏ qua. Đừng nhét
/// vào đây thứ đổi mỗi giây (số giây còn lại, phần trăm…) — làm vậy là buộc
/// phải cập nhật liên tục, đúng cái bẫy đang tránh.
struct WorkoutAttributes: ActivityAttributes {
    /// Phần thay đổi được của widget.
    struct ContentState: Codable, Hashable {
        /// Mốc pha hiện tại bắt đầu và kết thúc, giờ tuyệt đối.
        ///
        /// Sinh ra từ `Engine.originMs` nên BẤT BIẾN suốt một lần chạy: app bị
        /// treo 200 giây rồi tỉnh lại, hai mốc này vẫn y nguyên. Nhờ vậy so
        /// sánh ContentState mới biết được lúc nào thật sự cần đẩy cập nhật.
        var phaseStart: Date
        var phaseEnd: Date

        /// nil khi đang chạy; ngược lại là mốc đóng băng đồng hồ.
        /// Đưa thẳng vào tham số `pauseTime:`.
        var pausedAt: Date?

        /// "TẬP" / "NGHỈ" / "CHUẨN BỊ" / "HOÀN THÀNH".
        var label: String
        /// "Cố lên!", "Nghỉ giữa hiệp"…
        var sub: String
        /// "Rep 1/3 · Hiệp 2/4".
        var repSet: String
        /// Nhãn pha kế tiếp, đã có sẵn tiền tố ở phía widget.
        var next: String

        /// Màu của pha, dạng 0xRRGGBB. Widget cố tình không tự tra bảng màu:
        /// bảng nằm ở `PhaseTheme` bên app, một nguồn duy nhất.
        var colorHex: UInt32
        /// Tên SF Symbol cho Dynamic Island. Cũng do app quyết định.
        var icon: String

        /// Xong cả buổi: widget bỏ đồng hồ, hiện cúp.
        var isDone: Bool
    }

    // Không có phần tĩnh: mọi thứ đáng hiện đều đổi được giữa chừng (đổi pha,
    // tạm dừng, bỏ qua đều dịch mốc thời gian), nên chúng ở ContentState hết.
}
