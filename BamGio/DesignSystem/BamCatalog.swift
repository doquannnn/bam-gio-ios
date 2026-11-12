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

                    BamGroup(title: "Role colors") {
                        swatches([
                            ("background", BamColor.background), ("surface", BamColor.surface),
                            ("text", BamColor.text), ("textSecondary", BamColor.textSecondary),
                            ("action", BamColor.action), ("link", BamColor.link),
                            ("control", BamColor.control),
                            ("border", BamColor.border), ("track", BamColor.track),
                        ])
                    }

                    BamGroup(title: "Phases") {
                        ForEach(WorkoutPhaseKind.allCases, id: \.self) { kind in
                            HStack {
                                BamPhaseBadge(kind: kind)
                                Spacer()
                                Text(kind.encouragement).bamFont(.small).foregroundStyle(BamColor.textSecondary)
                            }
                            .padding(.vertical, BamSpace.s3)
                        }
                    }

                    BamGroup(title: "Type") {
                        VStack(alignment: .leading, spacing: BamSpace.s2) {
                            Text("Title 34").bamFont(.title)
                            Text("Group 22").bamFont(.group)
                            Text("Field label 17").bamFont(.fieldLabel)
                            Text("Small 13").bamFont(.small)
                            Text("Caption 12").bamFont(.caption)
                            Text("9:25").bamFont(.metric).monospacedDigit()
                            Text("15").bamFont(.countdown).monospacedDigit()
                        }
                        .foregroundStyle(BamColor.text)
                        .padding(.vertical, BamSpace.s4)
                    }

                    // Nút kính đặt ngoài thẻ, trên nền màn hình như khi dùng thật.
                    Text("Glass controls").bamFont(.group).foregroundStyle(BamColor.text)
                        .padding(.top, BamSpace.s6)
                    GlassEffectContainer(spacing: BamGlass.containerSpacing) {
                        VStack(spacing: BamSpace.s3) {
                            Button("Primary") {}.buttonStyle(BamPillButtonStyle())
                            Button("Secondary") {}.buttonStyle(BamPillButtonStyle(prominence: .secondary))
                            Button("Disabled") {}.buttonStyle(BamPillButtonStyle()).disabled(true)
                            HStack(spacing: BamSpace.s8) {
                                BamSessionControl(title: "End", systemImage: "stop.fill") {}
                                BamSessionControl(title: "Pause", systemImage: "pause.fill", isPrimary: true) {}
                                BamSessionControl(title: "Skip", systemImage: "forward.end.fill") {}
                            }
                        }
                        .padding(.top, BamSpace.s3)
                    }

                    BamGroup(title: "Fields") {
                        BamFieldRow(title: "Reps", hint: "Each rep contains several sets") {
                            BamNumberStepper(title: "Reps", value: $count, range: 1...99, step: 1,
                                             field: SettingField.reps, focus: $focus)
                        }
                        BamFieldRow(title: "Work per set", hint: "Value at the lower limit") {
                            BamNumberStepper(title: "Work per set", value: $seconds, range: 30...3599, step: 5,
                                             field: SettingField.work, focus: $focus)
                        }
                        TickVolumeRow(volume: $volume)
                    }

                    BamGroup(title: "Status") {
                        VStack(alignment: .leading, spacing: BamSpace.s3) {
                            HStack {
                                BamStatusPill(text: "Running", systemImage: "figure.strengthtraining.functional")
                                BamStatusPill(text: "Paused", systemImage: "pause.fill", tone: .info)
                                BamStatusPill(text: "Error", systemImage: "exclamationmark.triangle", tone: .warning)
                            }
                            BamNotice(message: "Health permission to write Workouts is missing.", systemImage: "heart.text.clipboard")
                            HStack { BamMetricCard(title: "Total time", value: "9:25", tint: BamColor.link); BamMetricCard(title: "Total sets", value: "12 sets", font: .metricCompact, tint: WorkoutPhaseKind.restRep.colors.main) }
                            BamPhaseTimeline(phases: WorkoutConfig(restRep: 30).phases, progress: 0.3)
                            BamPhaseLegend()
                        }
                        .padding(.vertical, BamSpace.s4)
                    }
                }
                .padding(.vertical, BamSpace.s6)
            }
        }
        .background(BamColor.background)
        .preferredColorScheme(.dark)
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
