import SwiftUI

// Token thiết kế BamGio, chuyển từ `@layer tokens` trong `src/styles.css` của PWA.
// Đây là nguồn màu, cỡ chữ, khoảng cách và bo góc duy nhất cho app và Live Activity.
// View không tự viết hex, cỡ chữ hoặc bán kính. Xem docs/ios-ui-foundation.md.

// MARK: - Màu theo vai trò

enum BamColor {
    /// `--color-bg`: nền màn hình đang tập, nền thẻ trên màn hình cài đặt.
    static let background = Color(bamHex: 0xFFFFFF)
    /// `--color-surface`: nền màn hình cài đặt, nút phụ, ô nhập.
    static let surface = Color(bamHex: 0xF1F4FA)
    static let text = Color(bamHex: 0x202422)
    static let textSecondary = Color(bamHex: 0x535B59)
    static let action = Color(bamHex: 0x0B57D0)
    static let actionPressed = Color(bamHex: 0x0842A0)
    static let onAction = Color.white
    static let metric = Color(bamHex: 0x97EEE3)
    static let onMetric = Color(bamHex: 0x004D47)
    static let border = Color(bamHex: 0xE2E7EE)
    static let track = Color(bamHex: 0xDCE4E8)
}

/// Mỗi pha có cặp `main` (vòng, timeline, chữ badge trên nền sáng) và `soft`
/// (nền badge trên nền sáng; chữ/viền trên nền tối như Dynamic Island).
struct BamPhaseColors {
    let main: Color
    let soft: Color
}

extension WorkoutPhaseKind {
    var colors: BamPhaseColors {
        switch self {
        case .prep: BamPhaseColors(main: Color(bamHex: 0x825500), soft: Color(bamHex: 0xFFF0CE))
        case .work: BamPhaseColors(main: Color(bamHex: 0x006F65), soft: Color(bamHex: 0xD5F4E8))
        case .restSet: BamPhaseColors(main: BamColor.action, soft: Color(bamHex: 0xE8F0FE))
        case .restRep: BamPhaseColors(main: Color(bamHex: 0x65509B), soft: Color(bamHex: 0xF0EAFA))
        }
    }
}

// MARK: - Khoảng cách, bo góc, kích thước, chuyển động

enum BamSpace {
    static let s1: CGFloat = 4
    static let s2: CGFloat = 8
    static let s3: CGFloat = 12
    static let s4: CGFloat = 16
    static let s5: CGFloat = 20
    static let s6: CGFloat = 24
    static let s8: CGFloat = 32
}

enum BamRadius {
    static let control: CGFloat = 16
    static let badge: CGFloat = 24
    static let card: CGFloat = 28
}

enum BamLayout {
    /// `.wrap` của PWA: nội dung không rộng quá 448pt, kể cả iPad/iPhone Mirroring.
    static let maxContentWidth: CGFloat = 448
    static let gutter: CGFloat = 20
    /// Lề khi màn hẹp hơn `compactBreakpoint` (PWA: 16px dưới 375px).
    static let compactGutter: CGFloat = 16
    static let compactBreakpoint: CGFloat = 375
    /// Vùng chạm tối thiểu BamGio chọn, lớn hơn mức 44pt của HIG.
    static let minTarget: CGFloat = 48
    static let controlTarget: CGFloat = 56
    static let primaryControl: CGFloat = 80
    static let ringMaxSize: CGFloat = 320
    static let ringLineWidth: CGFloat = 10
}

/// Cỡ SF Symbol trong nút và huy hiệu (`ICON.*(size)` của PWA).
enum BamIconSize {
    static let button: CGFloat = 17
    static let field: CGFloat = 20
    static let control: CGFloat = 21
    static let primaryControl: CGFloat = 28
    static let badge: CGFloat = 34
}

enum BamMotion {
    static let press: Double = 0.12
    static let state: Double = 0.18
}

// MARK: - Chữ

/// Cỡ chữ của PWA, co giãn theo Dynamic Type quanh text style gần nhất.
/// Font hệ thống (SF Pro), không dùng `.rounded` để khớp `-apple-system` của PWA.
struct BamFont {
    let size: CGFloat
    let weight: Font.Weight
    let relativeTo: Font.TextStyle
    var tracking: CGFloat = 0

    static let caption = BamFont(size: 12, weight: .regular, relativeTo: .caption)
    static let small = BamFont(size: 13, weight: .regular, relativeTo: .footnote)
    static let smallEmphasis = BamFont(size: 13, weight: .semibold, relativeTo: .footnote)
    static let pill = BamFont(size: 11, weight: .semibold, relativeTo: .caption2)
    static let line = BamFont(size: 14, weight: .regular, relativeTo: .subheadline)
    static let label = BamFont(size: 14, weight: .medium, relativeTo: .subheadline)
    static let badge = BamFont(size: 14, weight: .semibold, relativeTo: .subheadline)
    static let fieldLabel = BamFont(size: 15, weight: .semibold, relativeTo: .subheadline)
    static let body = BamFont(size: 16, weight: .regular, relativeTo: .body)
    static let button = BamFont(size: 16, weight: .semibold, relativeTo: .body)
    static let value = BamFont(size: 20, weight: .semibold, relativeTo: .title3)
    static let group = BamFont(size: 20, weight: .semibold, relativeTo: .title3, tracking: -0.3)
    static let finishMetric = BamFont(size: 25, weight: .semibold, relativeTo: .title2)
    static let title = BamFont(size: 26, weight: .semibold, relativeTo: .title, tracking: -0.6)
    static let doneTitle = BamFont(size: 27, weight: .semibold, relativeTo: .title, tracking: -0.6)
    static let metricCompact = BamFont(size: 30, weight: .semibold, relativeTo: .largeTitle)
    static let metric = BamFont(size: 34, weight: .semibold, relativeTo: .largeTitle)
    /// Số đếm ngược trong vòng; dùng `countdownMinutes` khi có phút.
    static let countdown = BamFont(size: 96, weight: .medium, relativeTo: .largeTitle, tracking: -4)
    static let countdownMinutes = BamFont(size: 64, weight: .medium, relativeTo: .largeTitle, tracking: -2)
}

private struct BamFontModifier: ViewModifier {
    let font: BamFont
    @ScaledMetric private var size: CGFloat

    init(_ font: BamFont) {
        self.font = font
        _size = ScaledMetric(wrappedValue: font.size, relativeTo: font.relativeTo)
    }

    func body(content: Content) -> some View {
        content
            .font(.system(size: size, weight: font.weight))
            .tracking(font.tracking)
    }
}

extension View {
    /// Áp dụng một cỡ chữ của design system, có co giãn Dynamic Type.
    func bamFont(_ font: BamFont) -> some View {
        modifier(BamFontModifier(font))
    }
}

extension Color {
    init(bamHex hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}
