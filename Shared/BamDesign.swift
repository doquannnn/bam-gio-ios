import SwiftUI

// Token thiết kế BamGio. Bảng màu, chữ và bo góc theo style "Apple iPhone Duo" của
// Refero Styles (nền trắng/xám nhạt phẳng, một màu xanh nhấn, thẻ bo 28, nút pill);
// lớp điều khiển nổi dùng Liquid Glass của iOS 26 (`BamGlass`).
// Đây là nguồn màu, cỡ chữ, khoảng cách và bo góc duy nhất cho app và Live Activity.
// View không tự viết hex, cỡ chữ hoặc bán kính. Xem docs/ios-ui-foundation.md.

// MARK: - Màu theo vai trò

enum BamColor {
    /// Gallery White: nền màn hình đang tập, nền thẻ trên màn hình cài đặt.
    static let background = Color(bamHex: 0xFFFFFF)
    /// Studio Mist: nền màn hình cài đặt.
    static let surface = Color(bamHex: 0xF5F5F7)
    /// Control Gray: nền điều khiển phẳng nằm trong thẻ (nút −/+, ô số).
    static let control = Color(bamHex: 0xE6E6E8)
    /// Ink.
    static let text = Color(bamHex: 0x1D1D1F)
    /// Slate: đủ 4.5:1 trên cả `background` và `surface`.
    static let textSecondary = Color(bamHex: 0x707070)
    /// Pricing Blue: chỉ dùng làm màu nhuộm kính của hành động chính, công tắc, thanh trượt.
    static let action = Color(bamHex: 0x0071E3)
    /// Apple Blue: chữ/biểu tượng xanh trên nền sáng (đậm hơn `action` để đủ tương phản).
    static let link = Color(bamHex: 0x0066CC)
    static let onAction = Color.white
    /// Hairline Silver: đường kẻ 1pt.
    static let border = Color(bamHex: 0xD6D6D6)
    static let track = Color(bamHex: 0xE6E6E8)

    // Chỉ dùng cho icon app (scripts/render-app-icons.swift), không dùng trong giao diện.
    static let actionPressed = link
    static let metric = Color(bamHex: 0x97EEE3)
    static let onMetric = Color(bamHex: 0x004D47)
}

// MARK: - Liquid Glass

/// Kính chỉ dành cho lớp điều khiển nổi trên nội dung (nút hành động, nút điều khiển
/// buổi tập, thanh nút dưới). Thẻ, hàng và nhãn trạng thái là nội dung: giữ phẳng.
enum BamGlass {
    /// Nút phụ và nút biểu tượng.
    static var control: Glass { .regular.interactive() }
    /// Hành động chính: kính nhuộm `BamColor.action`, chữ `onAction`.
    static var action: Glass { .regular.tint(BamColor.action).interactive() }
    /// Khoảng cách để các khối kính cạnh nhau hoà vào nhau trong `GlassEffectContainer`.
    static let containerSpacing: CGFloat = 24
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
        case .restSet: BamPhaseColors(main: BamColor.link, soft: Color(bamHex: 0xE8F0FE))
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

/// Thang chữ SF Pro 12/14/17/21/28 của style Apple, co giãn theo Dynamic Type quanh
/// text style gần nhất. Font hệ thống, không dùng `.rounded`.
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
    static let body = BamFont(size: 17, weight: .regular, relativeTo: .body)
    static let button = BamFont(size: 17, weight: .semibold, relativeTo: .body)
    static let value = BamFont(size: 21, weight: .semibold, relativeTo: .title3)
    static let group = BamFont(size: 21, weight: .semibold, relativeTo: .title3, tracking: -0.3)
    static let finishMetric = BamFont(size: 24, weight: .semibold, relativeTo: .title2)
    static let title = BamFont(size: 28, weight: .semibold, relativeTo: .title, tracking: -0.6)
    static let doneTitle = BamFont(size: 28, weight: .semibold, relativeTo: .title, tracking: -0.6)
    static let metricCompact = BamFont(size: 30, weight: .semibold, relativeTo: .largeTitle)
    static let metric = BamFont(size: 34, weight: .semibold, relativeTo: .largeTitle)
    /// Số đếm ngược trong vòng; dùng `countdownMinutes` khi có phút.
    static let countdown = BamFont(size: 96, weight: .semibold, relativeTo: .largeTitle, tracking: -4)
    static let countdownMinutes = BamFont(size: 64, weight: .semibold, relativeTo: .largeTitle, tracking: -2)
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
