import SwiftUI

// Catalog component, tương ứng `design/ui/` của PWA. Chỉ dùng trong Xcode Previews:
// mở canvas, đổi chiều rộng bằng Resizable Canvas và Dynamic Type bằng Canvas overrides.

private struct BamCatalog: View {
    @State private var count = 3
    @State private var seconds = 30
    @State private var volume: Float = 0.45
    @FocusState private var focus: SettingField?

    var body: some View {
        ScrollView {
            BamScreenContent {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Catalog BamGio").bamFont(.title).foregroundStyle(BamColor.text)

                    BamGroup(title: "Màu theo vai trò") {
                        swatches([
                            ("background", BamColor.background), ("surface", BamColor.surface),
                            ("text", BamColor.text), ("textSecondary", BamColor.textSecondary),
                            ("action", BamColor.action), ("actionPressed", BamColor.actionPressed),
                            ("metric", BamColor.metric), ("onMetric", BamColor.onMetric),
                            ("border", BamColor.border), ("track", BamColor.track),
                        ])
                    }

                    BamGroup(title: "Pha") {
                        ForEach(WorkoutPhaseKind.allCases, id: \.self) { kind in
                            HStack {
                                BamPhaseBadge(kind: kind)
                                Spacer()
                                Text(kind.encouragement).bamFont(.small).foregroundStyle(BamColor.textSecondary)
                            }
                            .padding(.vertical, BamSpace.s3)
                        }
                    }

                    BamGroup(title: "Chữ") {
                        VStack(alignment: .leading, spacing: BamSpace.s2) {
                            Text("Tiêu đề 26").bamFont(.title)
                            Text("Nhóm 20").bamFont(.group)
                            Text("Nhãn hàng 15").bamFont(.fieldLabel)
                            Text("Phụ 13").bamFont(.small)
                            Text("Chú thích 12").bamFont(.caption)
                            Text("9:25").bamFont(.metric).monospacedDigit()
                            Text("15").bamFont(.countdown).monospacedDigit()
                        }
                        .foregroundStyle(BamColor.text)
                        .padding(.vertical, BamSpace.s4)
                    }

                    BamGroup(title: "Nút") {
                        VStack(spacing: BamSpace.s3) {
                            Button("Chính") {}.buttonStyle(BamPillButtonStyle())
                            Button("Phụ") {}.buttonStyle(BamPillButtonStyle(prominence: .secondary))
                            Button("Vô hiệu") {}.buttonStyle(BamPillButtonStyle()).disabled(true)
                            HStack(spacing: BamSpace.s8) {
                                BamSessionControl(title: "Kết thúc", systemImage: "stop.fill") {}
                                BamSessionControl(title: "Tạm dừng", systemImage: "pause.fill", isPrimary: true) {}
                                BamSessionControl(title: "Bỏ qua", systemImage: "forward.end.fill") {}
                            }
                        }
                        .padding(.vertical, BamSpace.s4)
                    }

                    BamGroup(title: "Trường") {
                        BamFieldRow(title: "Số rep", hint: "Mỗi rep gồm nhiều hiệp") {
                            BamNumberStepper(title: "Số rep", value: $count, range: 1...99, step: 1,
                                             field: SettingField.reps, focus: $focus)
                        }
                        BamFieldRow(title: "Thời gian mỗi hiệp", hint: "Giá trị chạm giới hạn dưới") {
                            BamNumberStepper(title: "Thời gian mỗi hiệp", value: $seconds, range: 30...3599, step: 5,
                                             field: SettingField.work, focus: $focus)
                        }
                        TickVolumeRow(volume: $volume)
                    }

                    BamGroup(title: "Trạng thái") {
                        VStack(alignment: .leading, spacing: BamSpace.s3) {
                            HStack {
                                BamStatusPill(text: "Đang chạy", systemImage: "figure.strengthtraining.functional")
                                BamStatusPill(text: "Tạm dừng", systemImage: "pause.fill", tone: .info)
                                BamStatusPill(text: "Lỗi", systemImage: "exclamationmark.triangle", tone: .warning)
                            }
                            BamNotice(message: "Chưa có quyền ghi Buổi tập vào Sức khỏe.", systemImage: "heart.text.clipboard")
                            HStack { BamMetricCard(title: "Tổng thời gian", value: "9:25"); BamMetricCard(title: "Tổng số hiệp", value: "12 hiệp", font: .metricCompact) }
                            BamPhaseTimeline(phases: WorkoutConfig(restRep: 30).phases, progress: 0.3)
                            BamPhaseLegend()
                        }
                        .padding(.vertical, BamSpace.s4)
                    }
                }
                .padding(.vertical, BamSpace.s6)
            }
        }
        .background(BamColor.surface)
    }

    private func swatches(_ items: [(String, Color)]) -> some View {
        FlowLayout(horizontalSpacing: BamSpace.s3, verticalSpacing: BamSpace.s3) {
            ForEach(items, id: \.0) { name, color in
                VStack(spacing: BamSpace.s1) {
                    RoundedRectangle(cornerRadius: BamRadius.control, style: .continuous)
                        .fill(color)
                        .strokeBorder(BamColor.border)
                        .frame(width: 64, height: 40)
                    Text(name).bamFont(.caption).foregroundStyle(BamColor.textSecondary)
                }
            }
        }
        .padding(.vertical, BamSpace.s4)
    }
}

#Preview("Catalog") { BamCatalog() }

#Preview("Catalog · 320 · chữ lớn", traits: .fixedLayout(width: 320, height: 900)) {
    BamCatalog().environment(\.dynamicTypeSize, .accessibility2)
}
