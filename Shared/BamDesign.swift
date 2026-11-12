import SwiftUI

// Token thiết kế BamGio. Lấy cảm hứng từ app Fitness của Apple: nền đen tuyền, thẻ xám
// đậm phẳng bo 28, một màu nhấn xanh lime (nút chính chữ đen), số liệu SF Pro Rounded
// tô màu, tiêu đề SF Pro đậm; lớp điều khiển nổi dùng Liquid Glass của iOS 26 (`BamGlass`).
// Đây là nguồn màu, cỡ chữ, khoảng cách và bo góc duy nhất cho app và Live Activity.
// View không tự viết hex, cỡ chữ hoặc bán kính. Xem docs/ios-ui-foundation.md.

// MARK: - Màu theo vai trò

enum BamColor {
    /// Đen tuyền: nền mọi màn hình (như Fitness).
    static let background = Color(bamHex: 0x000000)
    /// Xám thẻ: nền thẻ, nhóm và thẻ số liệu trên nền đen.
    static let surface = Color(bamHex: 0x1C1C1E)
    /// Xám điều khiển: nền điều khiển phẳng nằm trong thẻ (nút −/+, ô số, rãnh).
    static let control = Color(bamHex: 0x2C2C2E)
    static let text = Color.white
    /// Xám phụ: 5.2:1 trên `surface`, 6.2:1 trên `background`. Không đặt trên `control`.
    static let textSecondary = Color(bamHex: 0x8E8E93)
    /// Lime của Fitness: màu nhuộm kính hành động chính, công tắc, thanh trượt.
    static let action = Color(bamHex: 0xA6FF00)
    /// Chữ/biểu tượng nhấn trên nền tối (lime đủ tương phản trên đen và `surface`).
    static let link = Color(bamHex: 0xA6FF00)
    /// Chữ trên nền lime: đen (trắng trên lime không đủ tương phản).
    static let onAction = Color.black
    /// Đường kẻ 1pt giữa các hàng trong thẻ.
    static let border = Color(bamHex: 0x38383A)
    static let track = Color(bamHex: 0x2C2C2E)

    // Chỉ dùng cho icon app (scripts/render-app-icons.swift), không dùng trong giao diện.
    static let actionPressed = Color(bamHex: 0x7ACC00)
    static let metric = Color(bamHex: 0x97EEE3)
    static let onMetric = Color(bamHex: 0x004D47)
}

// MARK: - Liquid Glass

/// Kính chỉ dành cho lớp điều khiển nổi trên nội dung (nút hành động, nút điều khiển
/// buổi tập, thanh nút dưới). Thẻ, hàng và nhãn trạng thái là nội dung: giữ phẳng.
enum BamGlass {
    /// Nút phụ và nút biểu tượng: kính tối trong (app luôn chạy giao diện tối).
    static var control: Glass { .regular.interactive() }
    /// Hành động chính: kính nhuộm lime `BamColor.action`, chữ đen `onAction`.
    static var action: Glass { .regular.tint(BamColor.action).interactive() }
    /// Khoảng cách để các khối kính cạnh nhau hoà vào nhau trong `GlassEffectContainer`.
    static let containerSpacing: CGFloat = 24
}

/// Mỗi pha có cặp `main` (vòng, timeline, chữ badge, số đếm: màu sáng trên nền đen)
/// và `soft` (nền badge, rãnh vòng tiến độ: màu pha tối như vòng Move mờ của Fitness).
struct BamPhaseColors {
    let main: Color
    let soft: Color
}

extension WorkoutPhaseKind {
    var colors: BamPhaseColors {
        switch self {
        case .prep: BamPhaseColors(main: Color(bamHex: 0xFF9F0A), soft: Color(bamHex: 0x3A2500))
        case .work: BamPhaseColors(main: BamColor.action, soft: Color(bamHex: 0x263A00))
        case .restSet: BamPhaseColors(main: Color(bamHex: 0x1FC6FF), soft: Color(bamHex: 0x07303F))
        case .restRep: BamPhaseColors(main: Color(bamHex: 0xA98BFF), soft: Color(bamHex: 0x2C2448))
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
    /// Vòng dày như vòng Activity của Fitness.
    static let ringLineWidth: CGFloat = 20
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
    /// Lò xo cho chuyển màn và kính đổi hình (morph), cảm giác "chất lỏng" của Liquid Glass.
    static let glass: Animation = .spring(response: 0.42, dampingFraction: 0.78)
}

// MARK: - Chữ

/// Thang chữ theo Fitness: tiêu đề SF Pro đậm (tiêu đề lớn 34 như "Summary"), số liệu
/// SF Pro Rounded đậm. Co giãn theo Dynamic Type quanh text style gần nhất.
struct BamFont {
    let size: CGFloat
    let weight: Font.Weight
    let relativeTo: Font.TextStyle
    var tracking: CGFloat = 0
    var design: Font.Design = .default

    static let caption = BamFont(size: 12, weight: .regular, relativeTo: .caption)
    static let small = BamFont(size: 13, weight: .regular, relativeTo: .footnote)
    static let smallEmphasis = BamFont(size: 13, weight: .semibold, relativeTo: .footnote)
    static let pill = BamFont(size: 12, weight: .semibold, relativeTo: .caption2)
    static let line = BamFont(size: 15, weight: .regular, relativeTo: .subheadline)
    static let label = BamFont(size: 14, weight: .medium, relativeTo: .subheadline)
    static let badge = BamFont(size: 14, weight: .bold, relativeTo: .subheadline)
    static let fieldLabel = BamFont(size: 17, weight: .semibold, relativeTo: .body)
    static let body = BamFont(size: 17, weight: .regular, relativeTo: .body)
    static let button = BamFont(size: 18, weight: .bold, relativeTo: .body)
    static let value = BamFont(size: 21, weight: .semibold, relativeTo: .title3, design: .rounded)
    static let group = BamFont(size: 22, weight: .bold, relativeTo: .title3, tracking: -0.2)
    static let finishMetric = BamFont(size: 28, weight: .bold, relativeTo: .title2, design: .rounded)
    static let title = BamFont(size: 34, weight: .bold, relativeTo: .largeTitle, tracking: -0.4)
    static let doneTitle = BamFont(size: 28, weight: .bold, relativeTo: .title, tracking: -0.4)
    static let metricCompact = BamFont(size: 30, weight: .bold, relativeTo: .largeTitle, design: .rounded)
    static let metric = BamFont(size: 36, weight: .bold, relativeTo: .largeTitle, design: .rounded)
    /// Số đếm ngược trong vòng; dùng `countdownMinutes` khi có phút.
    static let countdown = BamFont(size: 96, weight: .bold, relativeTo: .largeTitle, tracking: -2, design: .rounded)
    static let countdownMinutes = BamFont(size: 64, weight: .bold, relativeTo: .largeTitle, tracking: -1, design: .rounded)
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
            .font(.system(size: size, weight: font.weight, design: font.design))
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
