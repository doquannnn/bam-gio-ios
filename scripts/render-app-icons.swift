import AppKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

// Vẽ các phương án icon BamGio từ token trong `Shared/BamDesign.swift`.
// Chạy: scripts/render-app-icons.sh [thư mục ra] hoặc scripts/render-app-icons.sh --install <phương án>

private let canvas: CGFloat = 1024

/// Một khúc trên vòng pha; `share` là tỉ lệ độ dài (tổng không cần bằng 1).
private struct RingSegment {
    let color: Color
    let share: Double
}

/// Vòng chia khúc bo tròn như `BamProgressRing`, chừa khe đều giữa các khúc.
private struct SegmentedRing: View {
    let segments: [RingSegment]
    let radius: CGFloat
    let lineWidth: CGFloat
    var gap: CGFloat = 28

    var body: some View {
        let circumference = 2 * .pi * radius
        // Đầu bo tròn lấn ra nửa nét mỗi bên, nên khe trên trim phải cộng thêm cả nét.
        let gapFraction = Double((gap + lineWidth) / circumference)
        let total = segments.reduce(0) { $0 + $1.share }
        let usable = 1 - gapFraction * Double(segments.count)
        let starts = segments.indices.map { index in
            segments[..<index].reduce(0) { $0 + $1.share / total * usable + gapFraction }
        }
        ZStack {
            ForEach(segments.indices, id: \.self) { index in
                let start = starts[index] + gapFraction / 2
                Circle()
                    .trim(from: start, to: start + segments[index].share / total * usable)
                    .stroke(segments[index].color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
            }
        }
        .rotationEffect(.degrees(-90))
        .frame(width: radius * 2, height: radius * 2)
    }
}

/// Tam giác phát có góc bo, căn theo trọng tâm để nhìn cân giữa vòng tròn.
private struct PlayGlyph: View {
    let color: Color
    let size: CGFloat

    var body: some View {
        let corner = size * 0.16
        Path { path in
            path.move(to: CGPoint(x: 0, y: 0))
            path.addLine(to: CGPoint(x: size * 0.88, y: size / 2))
            path.addLine(to: CGPoint(x: 0, y: size))
            path.closeSubpath()
        }
        .fill(color)
        .overlay(
            Path { path in
                path.move(to: CGPoint(x: 0, y: 0))
                path.addLine(to: CGPoint(x: size * 0.88, y: size / 2))
                path.addLine(to: CGPoint(x: 0, y: size))
                path.closeSubpath()
            }
            .stroke(color, style: StrokeStyle(lineWidth: corner, lineJoin: .round))
        )
        .frame(width: size * 0.88, height: size)
        .offset(x: size * 0.07)
    }
}

private extension WorkoutPhaseKind {
    static let ringOrder: [(WorkoutPhaseKind, Double)] = [
        (.prep, 0.14), (.work, 0.38), (.restSet, 0.2), (.restRep, 0.28),
    ]
}

// MARK: - Phương án

/// 1. Vòng pha: bốn màu pha quanh nút phát chính, nền trắng như màn hình tập.
private struct PhaseRingIcon: View {
    var body: some View {
        ZStack {
            BamColor.background
            SegmentedRing(
                segments: WorkoutPhaseKind.ringOrder.map { RingSegment(color: $0.0.colors.main, share: $0.1) },
                radius: 318, lineWidth: 104
            )
            Circle().fill(BamColor.action).frame(width: 300, height: 300)
            PlayGlyph(color: BamColor.onAction, size: 130)
        }
    }
}

/// 2. Đếm ngược mint: thẻ số liệu phóng to, vòng tiến độ và số giây.
private struct MintCountdownIcon: View {
    var body: some View {
        ZStack {
            BamColor.metric
            Circle().stroke(BamColor.onMetric.opacity(0.14), lineWidth: 84).frame(width: 640, height: 640)
            Circle()
                .trim(from: 0, to: 0.72)
                .stroke(BamColor.onMetric, style: StrokeStyle(lineWidth: 84, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: 640, height: 640)
            Text("30")
                .font(.system(size: 330, weight: .semibold))
                .monospacedDigit()
                .tracking(-14)
                .foregroundStyle(BamColor.onMetric)
                .offset(x: -6)
        }
    }
}

/// 3. Xanh hành động: màu nút chính, vòng trắng và biểu tượng phát.
private struct ActionBlueIcon: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [BamColor.action, BamColor.actionPressed], startPoint: .top, endPoint: .bottom)
            Circle().stroke(BamColor.onAction.opacity(0.24), lineWidth: 92).frame(width: 650, height: 650)
            Circle()
                .trim(from: 0, to: 0.7)
                .stroke(BamColor.onAction, style: StrokeStyle(lineWidth: 92, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: 650, height: 650)
            PlayGlyph(color: BamColor.onAction, size: 230)
        }
    }
}

/// 4. Timeline: ba rep xếp chồng, mỗi rep gồm hiệp tập và nghỉ như `BamPhaseTimeline`.
private struct TimelineIcon: View {
    private struct Bar: Identifiable {
        let id: Int
        let parts: [(WorkoutPhaseKind, CGFloat)]
    }

    private let bars = [
        Bar(id: 0, parts: [(.prep, 1), (.work, 2.2), (.restSet, 1), (.work, 2.2)]),
        Bar(id: 1, parts: [(.restRep, 1.6), (.work, 2.2), (.restSet, 1), (.work, 1.6)]),
        Bar(id: 2, parts: [(.work, 2.2), (.restSet, 1), (.work, 2.2), (.restRep, 1)]),
    ]

    var body: some View {
        ZStack {
            BamColor.surface
            VStack(spacing: 52) {
                ForEach(bars) { bar in
                    let total = bar.parts.reduce(0) { $0 + $1.1 }
                    let width: CGFloat = 780
                    let spacing: CGFloat = 14
                    let usable = width - spacing * CGFloat(bar.parts.count - 1)
                    HStack(spacing: spacing) {
                        ForEach(bar.parts.indices, id: \.self) { index in
                            bar.parts[index].0.colors.main
                                .frame(width: usable * bar.parts[index].1 / total)
                        }
                    }
                    .frame(width: width, height: 156)
                    .clipShape(Capsule())
                }
            }
        }
    }
}

/// 5. Đồng hồ bấm giờ: nền màu pha Tập, mặt đồng hồ có cung đã chạy.
private struct StopwatchIcon: View {
    private let work = WorkoutPhaseKind.work.colors

    var body: some View {
        ZStack {
            work.main
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(work.soft)
                .frame(width: 150, height: 92)
                .offset(y: -392)
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(work.soft)
                .frame(width: 56, height: 80)
                .offset(y: -320)
            Circle().fill(work.soft).frame(width: 600, height: 600).offset(y: 40)
            Circle()
                .trim(from: 0, to: 0.3)
                .stroke(work.main.opacity(0.22), style: StrokeStyle(lineWidth: 240))
                .rotationEffect(.degrees(-90))
                .frame(width: 240, height: 240)
                .offset(y: 40)
            Capsule()
                .fill(work.main)
                .frame(width: 44, height: 236)
                .offset(y: -96)
                .rotationEffect(.degrees(108), anchor: .center)
                .offset(y: 40)
            Circle().fill(work.main).frame(width: 84, height: 84).offset(y: 40)
        }
    }
}

/// 6. Đêm: cách tô Dynamic Island (nền đen, nhấn bằng màu `soft`).
private struct NightRingIcon: View {
    var body: some View {
        ZStack {
            Color.black
            SegmentedRing(
                segments: WorkoutPhaseKind.ringOrder.map { RingSegment(color: $0.0.colors.soft, share: $0.1) },
                radius: 318, lineWidth: 104
            )
            PlayGlyph(color: BamColor.onAction, size: 200)
        }
    }
}

/// 7–8. Fitness tối: nền đen, vòng dày lime + cam (pha Tập + Chuẩn bị) trên rãnh màu tối
/// như vòng Activity; giữa là số đếm Rounded lime hoặc nút phát cam.
private struct FitnessRing: View {
    var body: some View {
        let work = WorkoutPhaseKind.work.colors
        let prep = WorkoutPhaseKind.prep.colors
        let line: CGFloat = 112
        let size: CGFloat = 680
        // Từ 12 giờ theo chiều kim đồng hồ: cam (Chuẩn bị) rồi lime (Tập), phần cuối để rãnh
        // trống màu tối để vòng đọc ra là đang đếm. Khe giữa hai khúc tính cả đầu bo tròn.
        let gap = Double((line + 30) / (.pi * size))
        ZStack {
            Circle().stroke(work.soft, lineWidth: line)
            arc(from: gap / 2, to: 0.24, color: prep.main, line: line)
            arc(from: 0.24 + gap, to: 0.74, color: work.main, line: line)
        }
        .frame(width: size, height: size)
    }

    private func arc(from: Double, to: Double, color: Color, line: CGFloat) -> some View {
        Circle()
            .trim(from: from, to: to)
            .stroke(color, style: StrokeStyle(lineWidth: line, lineCap: .round))
            .rotationEffect(.degrees(-90))
    }
}

private struct FitnessCountdownIcon: View {
    var body: some View {
        ZStack {
            BamColor.background
            FitnessRing()
            Text("30")
                .font(.system(size: 300, weight: .bold, design: .rounded))
                .monospacedDigit()
                .tracking(-10)
                .foregroundStyle(WorkoutPhaseKind.work.colors.main)
                .offset(x: -4)
        }
    }
}

private struct FitnessPlayIcon: View {
    var body: some View {
        ZStack {
            BamColor.background
            FitnessRing()
            PlayGlyph(color: WorkoutPhaseKind.prep.colors.main, size: 230)
        }
    }
}

// MARK: - Xuất ảnh

private let variants: [(String, AnyView)] = [
    ("phase-ring", AnyView(PhaseRingIcon())),
    ("mint-countdown", AnyView(MintCountdownIcon())),
    ("action-blue", AnyView(ActionBlueIcon())),
    ("timeline", AnyView(TimelineIcon())),
    ("stopwatch", AnyView(StopwatchIcon())),
    ("night-ring", AnyView(NightRingIcon())),
    ("fitness-countdown", AnyView(FitnessCountdownIcon())),
    ("fitness-play", AnyView(FitnessPlayIcon())),
]

/// Kích thước theo `AppIcon.appiconset/Contents.json` hiện có.
private let sizes: [(String, Int)] = [
    ("AppIcon-1024.png", 1024), ("AppIcon-180.png", 180), ("AppIcon-120.png", 120),
    ("AppIcon-120@2.png", 120), ("AppIcon-87.png", 87), ("AppIcon-80.png", 80),
    ("AppIcon-60.png", 60), ("AppIcon-58.png", 58), ("AppIcon-40.png", 40),
]

/// App Store từ chối icon có kênh alpha, nên vẽ lại lên bitmap RGB đục.
private func writeOpaquePNG(_ image: CGImage, size: Int, to url: URL) throws {
    guard let context = CGContext(
        data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    ) else { throw CocoaError(.fileWriteUnknown) }
    context.interpolationQuality = .high
    context.draw(image, in: CGRect(x: 0, y: 0, width: size, height: size))
    guard let output = context.makeImage(),
          let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
    else { throw CocoaError(.fileWriteUnknown) }
    CGImageDestinationAddImage(destination, output, nil)
    guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
}

@MainActor
private func render(_ view: AnyView) throws -> CGImage {
    let renderer = ImageRenderer(content: view.frame(width: canvas, height: canvas))
    renderer.scale = 1
    guard let image = renderer.cgImage else { throw CocoaError(.fileWriteUnknown) }
    return image
}

@main
struct RenderAppIcons {
    @MainActor
    static func main() throws {
        let arguments = CommandLine.arguments
        switch (arguments.count, arguments.dropFirst().first) {
        case (4, "--install"):
            // Ghi đủ bộ kích thước của một phương án vào AppIcon.appiconset.
            guard let view = variants.first(where: { $0.0 == arguments[2] })?.1 else {
                print("Không có phương án \(arguments[2]). Có: \(variants.map(\.0).joined(separator: ", "))")
                exit(64)
            }
            let image = try render(view)
            let folder = URL(fileURLWithPath: arguments[3], isDirectory: true)
            for (file, size) in sizes {
                try writeOpaquePNG(image, size: size, to: folder.appendingPathComponent(file))
            }
            print("Đã cài \(arguments[2]) vào \(folder.path)")
        case (2, _):
            // Mỗi phương án một ảnh 1024 để xem và so sánh.
            let root = URL(fileURLWithPath: arguments[1], isDirectory: true)
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            for (name, view) in variants {
                try writeOpaquePNG(try render(view), size: 1024, to: root.appendingPathComponent("\(name).png"))
                print("Đã vẽ \(name)")
            }
        default:
            print("Cách dùng: render-app-icons <thư mục ra> | --install <phương án> <appiconset>")
            exit(64)
        }
    }
}
