import SwiftUI

extension Color {
    /// Dựng màu từ 0xRRGGBB. Dùng chung cho app và widget nên nằm ở
    /// `BamGioShared/` — bảng màu thật thì ở `PhaseTheme` bên app.
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}
