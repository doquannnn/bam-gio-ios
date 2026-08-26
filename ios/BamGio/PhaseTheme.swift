import SwiftUI
import BamGioCore

/// Màu và nhãn tiếng Việt cho từng pha. Cổng sang từ `src/js/theme.js`.
/// Giọng ngắn, không đổi sang tiếng Anh.
struct PhaseTheme {
    let color: Color
    let dim: Color
    let label: String
    let sub: String
}

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

enum Theme {
    static let prep = PhaseTheme(
        color: Color(hex: 0xFBBF24), dim: Color(hex: 0xFBBF24).opacity(0.13),
        label: "CHUẨN BỊ", sub: "Sẵn sàng nào!")
    static let work = PhaseTheme(
        color: Color(hex: 0x34D399), dim: Color(hex: 0x34D399).opacity(0.13),
        label: "TẬP", sub: "Cố lên!")
    static let restSet = PhaseTheme(
        color: Color(hex: 0x38BDF8), dim: Color(hex: 0x38BDF8).opacity(0.13),
        label: "NGHỈ", sub: "Nghỉ giữa hiệp")
    static let restRep = PhaseTheme(
        color: Color(hex: 0x818CF8), dim: Color(hex: 0x818CF8).opacity(0.13),
        label: "NGHỈ", sub: "Nghỉ giữa rep")
    static let done = PhaseTheme(
        color: Color(hex: 0x34D399), dim: Color(hex: 0x34D399).opacity(0.13),
        label: "HOÀN THÀNH", sub: "")

    /// Theme của một pha; nil rơi về theme "tập", đúng như bản JS.
    static func of(_ phase: Phase?) -> PhaseTheme {
        switch phase?.kind {
        case .prep: prep
        case .work: work
        case .restSet: restSet
        case .restRep: restRep
        case nil: work
        }
    }
}

/// Nhãn ngắn cho dòng "Tiếp theo:".
func describeNext(_ phase: Phase?) -> String {
    guard let phase else { return "Kết thúc buổi tập" }
    switch phase.kind {
    case .work: return "Tập · Rep \(phase.rep) · Hiệp \(phase.set)"
    case .prep: return "Chuẩn bị"
    case .restSet: return "Nghỉ giữa hiệp"
    case .restRep: return "Nghỉ giữa rep"
    }
}

/// Dòng "Rep x/y · Hiệp a/b" dưới số lớn — luôn là hiệp người tập ĐANG làm
/// hoặc SẮP làm.
///
/// Trong mô hình lịch tập, pha nghỉ mang số hiệp của hiệp VỪA XONG còn pha
/// chuẩn bị mang số hiệp SẮP TỚI: cùng chuỗi "Hiệp 1/4" mà hai nghĩa ngược
/// nhau. Trên màn hình thì phải nhất quán — nếu không, lúc nghỉ giữa hiệp 1 và
/// hiệp 2 sẽ hiện "Hiệp 1/4" trong khi dòng ngay dưới ghi "Tiếp theo: Hiệp 2".
///
/// Sau mỗi pha nghỉ/chuẩn bị luôn có một pha tập (lịch tập kết thúc bằng pha
/// tập), nên `nextPhase` chính là chỗ lấy số đúng.
func describeRepSet(_ phase: Phase?, _ nextPhase: Phase?, _ cfg: Config?) -> String {
    guard let phase, let cfg else { return "" }
    let p = phase.kind == .work ? phase : (nextPhase ?? phase)
    return "Rep \(p.rep)/\(cfg.reps) · Hiệp \(p.set)/\(cfg.sets)"
}
