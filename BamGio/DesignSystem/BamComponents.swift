import SwiftUI

// Component dùng chung của app, tương ứng `@layer components` của PWA.
// Component nhận giá trị và callback; không đọc WorkoutStore, không tự lưu dữ liệu.

// MARK: - Bố cục màn hình

/// Khung nội dung `.wrap`: rộng tối đa 448pt, căn giữa, lề 20pt (16pt khi hẹp).
struct BamScreenContent<Content: View>: View {
    @ViewBuilder var content: Content
    @State private var width: CGFloat = 390

    var body: some View {
        content
            .frame(maxWidth: BamLayout.maxContentWidth)
            .padding(.horizontal, width < BamLayout.compactBreakpoint ? BamLayout.compactGutter : BamLayout.gutter)
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}

// MARK: - Nút

/// Nút pill cao 56pt, rộng hết chỗ. Là lớp điều khiển nổi nên dùng Liquid Glass:
/// `.primary` nhuộm màu hành động, `.secondary` kính trong. Kính `interactive` tự xử lý
/// hiệu ứng nhấn và Giảm chuyển động/Giảm trong suốt của hệ thống.
struct BamPillButtonStyle: ButtonStyle {
    enum Prominence { case primary, secondary }
    var prominence: Prominence = .primary
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let primary = prominence == .primary
        configuration.label
            .bamFont(.button)
            .multilineTextAlignment(.center)
            .foregroundStyle(primary ? BamColor.onAction : BamColor.text)
            .padding(.horizontal, BamSpace.s4)
            .frame(maxWidth: .infinity, minHeight: BamLayout.controlTarget)
            .contentShape(Capsule())
            .glassEffect(primary ? BamGlass.action : BamGlass.control, in: .capsule)
            .opacity(isEnabled ? 1 : 0.4)
    }
}

/// Nút tròn chỉ có biểu tượng, đường kính 48 hoặc 56pt.
/// `.glass` cho nút nổi trên nền màn hình; `.fill` cho nút nằm trong thẻ nội dung
/// (ví dụ −/+ của ô số), nơi kính không có gì phía sau để khúc xạ.
struct BamIconButtonStyle: ButtonStyle {
    enum Surface { case glass, fill }
    var diameter: CGFloat = BamLayout.minTarget
    var surface: Surface = .glass
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: diameter >= BamLayout.controlTarget ? BamIconSize.control : BamIconSize.button, weight: .medium))
            .foregroundStyle(BamColor.text)
            .frame(width: diameter, height: diameter)
            .background {
                if surface == .fill {
                    Circle().fill(configuration.isPressed ? BamColor.border : BamColor.control)
                }
            }
            .contentShape(Circle())
            .glassEffect(surface == .glass ? BamGlass.control : .identity, in: .circle)
            .opacity(isEnabled ? 1 : 0.4)
    }
}

/// Nút chính 80pt của buổi tập: kính nhuộm màu hành động.
struct BamPrimaryControlStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: BamIconSize.primaryControl, weight: .semibold))
            .foregroundStyle(BamColor.onAction)
            .frame(width: BamLayout.primaryControl, height: BamLayout.primaryControl)
            .contentShape(Circle())
            .glassEffect(BamGlass.action, in: .circle)
            .opacity(isEnabled ? 1 : 0.4)
    }
}

/// `.ctrl`: nút điều khiển buổi tập kèm nhãn bên dưới.
struct BamSessionControl: View {
    let title: String
    let systemImage: String
    var isPrimary = false
    let action: () -> Void

    var body: some View {
        VStack(spacing: BamSpace.s2) {
            Group {
                if isPrimary {
                    Button(action: action) {
                        Image(systemName: systemImage).contentTransition(.symbolEffect(.replace))
                    }
                        .buttonStyle(BamPrimaryControlStyle())
                } else {
                    Button(action: action) { Image(systemName: systemImage) }
                        .buttonStyle(BamIconButtonStyle(diameter: BamLayout.controlTarget))
                }
            }
            .accessibilityLabel(title)
            Text(title)
                .bamFont(.small)
                .foregroundStyle(BamColor.textSecondary)
                .accessibilityHidden(true)
        }
    }
}

// MARK: - Thẻ và nhóm

/// `.group` + `.card.fields`: tiêu đề nhóm, ghi chú tùy chọn và thẻ chứa các hàng.
/// Đường kẻ chỉ nằm giữa hai hàng liền nhau (`.field + .field`).
struct BamGroup<Content: View>: View {
    let title: String
    var note: String? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .bamFont(.group)
                .foregroundStyle(BamColor.text)
                .accessibilityAddTraits(.isHeader)
                .padding(.leading, BamSpace.s1)
                .padding(.bottom, BamSpace.s3)
            if let note {
                Text(note)
                    .bamFont(.small)
                    .foregroundStyle(BamColor.textSecondary)
                    .padding(.horizontal, BamSpace.s1)
                    .padding(.bottom, BamSpace.s3)
            }
            VStack(spacing: 0) {
                Group(subviews: content) { rows in
                    ForEach(rows.indices, id: \.self) { index in
                        if index > 0 { BamColor.border.frame(height: 1) }
                        rows[index]
                    }
                }
            }
            .padding(.horizontal, BamSpace.s4)
            .padding(.vertical, BamSpace.s1)
            .background(BamColor.surface, in: RoundedRectangle(cornerRadius: BamRadius.card, style: .continuous))
        }
        .padding(.top, BamSpace.s6)
    }
}

/// `.field`: nhãn + gợi ý bên trái, điều khiển bên phải.
/// Khi chữ lớn hoặc thẻ hẹp hơn 300pt, điều khiển xuống dòng (container query của PWA).
struct BamFieldRow<Control: View>: View {
    let title: String
    let hint: String
    @ViewBuilder var control: Control
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var width: CGFloat = 320

    var body: some View {
        let stacked = dynamicTypeSize.isAccessibilitySize || width < 300
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .trailing, spacing: BamSpace.s3))
            : AnyLayout(HStackLayout(spacing: BamSpace.s2))
        layout {
            VStack(alignment: .leading, spacing: BamSpace.s1) {
                Text(title)
                    .bamFont(.fieldLabel)
                    .foregroundStyle(BamColor.text)
                Text(hint)
                    .bamFont(.caption)
                    .foregroundStyle(BamColor.textSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            control
        }
        .padding(.vertical, BamSpace.s4)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}

/// Thẻ số liệu kiểu ô "Steps" của Fitness: tiêu đề đậm trắng, số Rounded lớn tô màu.
struct BamMetricCard: View {
    let title: String
    let value: String
    var font: BamFont = .metric
    /// Màu số liệu; mặc định trắng. Màu chỉ trang trí, tiêu đề đã nói ý nghĩa.
    var tint: Color = BamColor.text

    var body: some View {
        VStack(alignment: .leading, spacing: BamSpace.s2) {
            Text(title).bamFont(.fieldLabel).foregroundStyle(BamColor.text)
            Text(value)
                .bamFont(font)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundStyle(tint)
        }
        // Cao bằng thẻ bên cạnh khi đặt trong HStack có `fixedSize` dọc.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(BamSpace.s5)
        .background(BamColor.surface, in: RoundedRectangle(cornerRadius: BamRadius.card, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Nhập số

/// `createNumberStepper` của PWA: ô số sửa trực tiếp và nút −/+ 48pt, nhấn giữ để lặp.
/// Bản nháp giữ tới khi rời ô hoặc bấm Xong; chỉ nhận chữ số, rỗng về `range.lowerBound`.
struct BamNumberStepper<Field: Hashable>: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    let step: Int
    let field: Field
    var focus: FocusState<Field?>.Binding
    @State private var draft = ""

    private var isFocused: Bool { focus.wrappedValue == field }

    var body: some View {
        HStack(spacing: 6) {
            Button { change(by: -step) } label: { Image(systemName: "minus") }
                .buttonStyle(BamIconButtonStyle(surface: .fill))
                .buttonRepeatBehavior(.enabled)
                .disabled(value <= range.lowerBound)
                .accessibilityLabel("Decrease \(title)")
            TextField(title, text: $draft)
                .focused(focus, equals: field)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.center)
                .bamFont(.value)
                .monospacedDigit()
                .foregroundStyle(BamColor.text)
                .frame(width: 64, height: BamLayout.minTarget)
                .background(BamColor.control, in: Capsule())
                .accessibilityLabel(title)
                .accessibilityValue("\(value)")
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: change(by: step)
                    case .decrement: change(by: -step)
                    @unknown default: break
                    }
                }
            Button { change(by: step) } label: { Image(systemName: "plus") }
                .buttonStyle(BamIconButtonStyle(surface: .fill))
                .buttonRepeatBehavior(.enabled)
                .disabled(value >= range.upperBound)
                .accessibilityLabel("Increase \(title)")
        }
        .sensoryFeedback(.selection, trigger: value)
        .onAppear { draft = String(value) }
        .onChange(of: value) { _, newValue in
            if !isFocused { draft = String(newValue) }
        }
        .onChange(of: draft) { _, newValue in
            let digits = String(newValue.filter(\.isNumber).prefix(4))
            if digits != newValue { draft = digits }
            // Ghi ngay số hợp lệ đang gõ: bấm Bắt đầu không làm ô mất focus trước khi
            // đọc cấu hình, nên đợi blur sẽ bỏ mất giá trị vừa nhập.
            if isFocused, let number = Int(digits), range.contains(number), number != value {
                value = number
            }
        }
        .onChange(of: isFocused) { _, focused in
            if !focused { commit() }
        }
    }

    private func clamp(_ number: Int) -> Int { min(range.upperBound, max(range.lowerBound, number)) }

    private func change(by delta: Int) {
        // Chốt bản nháp đang gõ trước, như blur trước click trên PWA.
        if isFocused {
            commit()
            focus.wrappedValue = nil
        }
        value = clamp(value + delta)
        draft = String(value)
    }

    private func commit() {
        value = clamp(Int(draft) ?? range.lowerBound)
        draft = String(value)
    }
}

// MARK: - Nhãn trạng thái

/// Badge pha trong vòng đếm (`#phaseLabel`): chữ màu pha trên nền soft.
struct BamPhaseBadge: View {
    let kind: WorkoutPhaseKind

    var body: some View {
        Text(kind.title)
            .bamFont(.badge)
            .foregroundStyle(kind.colors.main)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(kind.colors.soft, in: Capsule())
    }
}

/// `.wake-pill`: nhãn trạng thái nhỏ, luôn có biểu tượng và chữ đi kèm màu.
struct BamStatusPill: View {
    enum Tone { case positive, info, warning }
    let text: String
    let systemImage: String
    var tone: Tone = .positive

    var body: some View {
        let colors: (foreground: Color, background: Color) = switch tone {
        case .positive: (WorkoutPhaseKind.work.colors.main, WorkoutPhaseKind.work.colors.soft)
        case .info: (WorkoutPhaseKind.restSet.colors.main, WorkoutPhaseKind.restSet.colors.soft)
        case .warning: (WorkoutPhaseKind.prep.colors.main, WorkoutPhaseKind.prep.colors.soft)
        }
        Label(text, systemImage: systemImage)
            .labelStyle(BamCompactLabelStyle(spacing: 6))
            .bamFont(.pill)
            .foregroundStyle(colors.foreground)
            .padding(.horizontal, 10)
            .padding(.vertical, BamSpace.s2)
            .background(colors.background, in: Capsule())
    }
}

/// Thông báo lỗi/quyền: dùng tông cảnh báo của design thay cho màu cam hệ thống.
struct BamNotice: View {
    let message: String
    let systemImage: String

    var body: some View {
        Label(message, systemImage: systemImage)
            .labelStyle(BamCompactLabelStyle(spacing: BamSpace.s2, alignment: .firstTextBaseline))
            .bamFont(.small)
            .foregroundStyle(WorkoutPhaseKind.prep.colors.main)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(BamSpace.s3)
            .background(WorkoutPhaseKind.prep.colors.soft, in: RoundedRectangle(cornerRadius: BamRadius.control, style: .continuous))
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct BamCompactLabelStyle: LabelStyle {
    var spacing: CGFloat
    var alignment: VerticalAlignment = .center

    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: alignment, spacing: spacing) {
            configuration.icon
            configuration.title
        }
    }
}

// MARK: - Timeline và vòng tiến độ

/// `.tl`: mỗi pha một khúc màu theo độ dài, có lớp che phần chưa tập.
struct BamPhaseTimeline: View {
    let phases: [WorkoutPhase]
    var progress: Double? = nil

    /// Quá số khúc này mỗi khúc mảnh hơn 1pt; vẽ một khối màu pha tập như PWA.
    private static let maxSegments = 160

    var body: some View {
        GeometryReader { geometry in
            let total = max(0.001, phases.last?.end ?? 1)
            let gaps = CGFloat(max(0, phases.count - 1))
            let usable = max(0, geometry.size.width - gaps)
            ZStack(alignment: .trailing) {
                if phases.count > Self.maxSegments {
                    WorkoutPhaseKind.work.colors.main.opacity(0.85)
                } else {
                    HStack(spacing: 1) {
                        ForEach(Array(phases.enumerated()), id: \.offset) { _, phase in
                            phase.kind.colors.main
                                .frame(width: usable * (phase.end - phase.start) / total)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                if let progress {
                    BamColor.track.opacity(0.9)
                        .frame(width: geometry.size.width * (1 - min(1, max(0, progress))))
                }
            }
        }
        .frame(height: 10)
        .background(BamColor.track)
        .clipShape(Capsule())
        .accessibilityHidden(true)
    }
}

/// `.legend`: chấm màu kèm nhãn chữ, xuống dòng khi thiếu chỗ.
struct BamPhaseLegend: View {
    var body: some View {
        FlowLayout(horizontalSpacing: BamSpace.s4, verticalSpacing: BamSpace.s2) {
            ForEach(WorkoutPhaseKind.allCases, id: \.self) { kind in
                HStack(spacing: 5) {
                    Circle().fill(kind.colors.main).frame(width: 8, height: 8)
                    Text(kind.shortTitle)
                }
            }
        }
        .bamFont(.caption)
        .foregroundStyle(BamColor.textSecondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Legend: " + WorkoutPhaseKind.allCases.map(\.shortTitle).joined(separator: ", "))
    }
}

/// Vòng tiến độ pha (`.ring-box`), dày như vòng Activity của Fitness; rãnh dùng màu
/// pha tối (`soft`). Khi chữ cỡ trợ năng, vòng đổi thành thẻ viền màu pha
/// để chữ không đè lên vòng — giống quy tắc container `max-width: 16rem` của PWA.
struct BamProgressRing<Content: View>: View {
    let fraction: Double
    let color: Color
    var track: Color = BamColor.track
    @ViewBuilder var content: Content
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            content
                .padding(.vertical, BamSpace.s6)
                .padding(.horizontal, BamSpace.s4)
                .frame(maxWidth: .infinity)
                .overlay(
                    RoundedRectangle(cornerRadius: BamRadius.card, style: .continuous)
                        .strokeBorder(color, lineWidth: 4)
                )
        } else {
            ZStack {
                Circle().stroke(track, lineWidth: BamLayout.ringLineWidth)
                Circle()
                    .trim(from: 0, to: min(1, max(0, fraction)))
                    .stroke(color, style: StrokeStyle(lineWidth: BamLayout.ringLineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                content.padding(BamSpace.s6 + BamLayout.ringLineWidth / 2)
            }
            .padding(BamLayout.ringLineWidth / 2)
            .frame(maxWidth: BamLayout.ringMaxSize)
            .aspectRatio(1, contentMode: .fit)
        }
    }
}

/// Xếp con theo hàng, tự xuống dòng (dùng cho chú giải và nhóm nút khi chữ lớn).
struct FlowLayout: Layout {
    var horizontalSpacing: CGFloat
    var verticalSpacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(proposal: proposal, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrange(proposal: ProposedViewSize(width: bounds.width, height: bounds.height), subviews: subviews)
        for (index, origin) in result.origins.enumerated() {
            subviews[index].place(at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y), proposal: .unspecified)
        }
    }

    private func arrange(proposal: ProposedViewSize, subviews: Subviews) -> (size: CGSize, origins: [CGPoint]) {
        let maxWidth = proposal.width ?? .infinity
        var origins: [CGPoint] = []
        var x: CGFloat = 0, y: CGFloat = 0, lineHeight: CGFloat = 0, widest: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > maxWidth {
                x = 0
                y += lineHeight + verticalSpacing
                lineHeight = 0
            }
            origins.append(CGPoint(x: x, y: y))
            x += size.width + horizontalSpacing
            lineHeight = max(lineHeight, size.height)
            widest = max(widest, x - horizontalSpacing)
        }
        return (CGSize(width: widest, height: y + lineHeight), origins)
    }
}
