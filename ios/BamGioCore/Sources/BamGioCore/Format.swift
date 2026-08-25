import Foundation

/// Định dạng & số học thuần — không đụng UI, không đụng thời gian thực.
/// Cổng sang từ `src/js/format.js`, giữ nguyên hành vi từng hàm.

/// Ép `v` về trong khoảng [min, max].
public func clamp<T: Comparable>(_ v: T, _ minimum: T, _ maximum: T) -> T {
    max(minimum, min(maximum, v))
}

/// Số giây → "m:ss" (dưới 1 giờ) hoặc "h:mm:ss".
/// Làm tròn về số nguyên gần nhất và không bao giờ trả số âm.
public func fmt(_ seconds: Double) -> String {
    // NaN/Infinity → 0, giống `Number.isFinite` bên JS. Cận trên chặn luôn
    // việc ép sang Int bị tràn (Swift sẽ crash chứ không lặng lẽ như JS).
    let safe = seconds.isFinite ? clamp(seconds, 0, 359_999_999) : 0
    return fmt(Int(safe.rounded()))
}

/// Số giây nguyên → chuỗi hiển thị.
public func fmt(_ seconds: Int) -> String {
    let s = max(0, seconds)
    let h = s / 3600
    let m = (s % 3600) / 60
    let x = s % 60
    let p = { (n: Int) in String(format: "%02d", n) }
    return h > 0 ? "\(h):\(p(m)):\(p(x))" : "\(m):\(p(x))"
}

/// Mili giây → chuỗi hiển thị, làm tròn LÊN.
/// Dùng cho "còn lại": còn 0.2s vẫn phải hiện 1 chứ không phải 0.
public func fmtRemainMs(_ ms: Int) -> String {
    let m = max(0, ms)
    return fmt((m + 999) / 1000)
}

/// Mili giây → chuỗi hiển thị, làm tròn XUỐNG.
/// Dùng cho "đã qua": mới chạy 0.9s thì vẫn là 0 giây.
public func fmtElapsedMs(_ ms: Int) -> String {
    fmt(max(0, ms) / 1000)
}

/// Đọc số nguyên người dùng gõ vào ô nhập. Rác → nil.
public func parseCount(_ raw: String) -> Int? {
    let digits = raw.filter(\.isASCII).filter(\.isNumber)
    guard !digits.isEmpty else { return nil }
    return Int(digits)
}
