# Nền tảng giao diện iOS BamGio

Ngày kiểm tra: **07/10/2026**. Phạm vi: app SwiftUI và Live Activity, iOS 26+,
build bằng **Xcode 27.0 (27A266a), Swift 6.4, SDK iOS 27.0**.

Nguồn thiết kế: repo PWA `doquannnn/bam-gio-tap-luyen`, nhánh `main`, commit
`d22c7477d7117b2894a0bd04df41a2d7dfe20b2a` (*Build reusable PWA UI foundation and
integrate redesign*). Gồm `src/styles.css` (token), `src/js/theme.js` (nhãn pha),
`docs/pwa-ui-foundation.md` (hợp đồng component) và ảnh duyệt trong `design/ui/`
và `design/pwa-redesign/`. Bản mẫu đã duyệt là đích hình ảnh; token trong
`src/styles.css` là số chính xác (ví dụ pha Tập `#006F65`, đậm hơn mẫu để đủ tương phản).

## Nghiên cứu nền tảng và quyết định

| Hạng mục | Áp dụng trong BamGio | Nguồn |
| --- | --- | --- |
| Xcode 27 / Swift 6.4 / SDK iOS 27 | Build và test bằng Xcode 27. Deployment target giữ iOS 26 | [Xcode 27 release notes](https://developer.apple.com/documentation/xcode-release-notes/xcode-27-release-notes) |
| Launch screen bắt buộc khi build bằng SDK 27 | `Info.plist` đã có `UILaunchScreen` | [iOS 27 release notes – UIKit](https://developer.apple.com/documentation/ios-ipados-release-notes/ios-ipados-27-release-notes) |
| `@State` thành macro, khởi tạo lười | Chỉ dùng `@State` cho giá trị cục bộ của view; không vừa gán mặc định vừa gán trong `init` | [What's new in SwiftUI (WWDC26)](https://developer.apple.com/videos/play/wwdc2026/269/), [TN3211](https://developer.apple.com/documentation/Technotes/tn3211-resolving-swiftUI-source-incompatibilities-for-state-and-contentbuilder) |
| `ContentBuilder` thay `ViewBuilder` | Giữ `@ViewBuilder` vì vẫn tương thích. Khi thêm builder mới có thể dùng `@ContentBuilder` để type-check nhanh hơn | WWDC26 #269 |
| App iPhone có thể đổi kích thước (iPhone Mirroring, iPad) | Bố cục theo kích thước thật, không theo model máy: `BamScreenContent` giới hạn 448pt, lề 16/20 theo chiều rộng | WWDC26 #269, iOS 27 release notes |
| Liquid Glass bản 2027 (độ trong do người dùng chỉnh) | Glass chỉ dành cho lớp điều hướng/điều khiển của hệ thống. BamGio không có nav bar hiển thị nên giữ nút đặc theo design. Thanh nút dưới dùng `safeAreaBar` để có scroll edge effect của hệ thống | WWDC26 #269, tài liệu Liquid Glass của Xcode |
| Dynamic Type | Mọi cỡ chữ đi qua `bamFont`, dùng `@ScaledMetric` co giãn theo text style gần nhất | HIG Typography |
| Vùng chạm | 48pt (lựa chọn của BamGio), lớn hơn mức tối thiểu 44pt của HIG | HIG Accessibility |
| Hỗ trợ trợ năng | `accessibilityAdjustableAction` cho ô số, `AccessibilityNotification.Announcement` khi đổi pha, `.updatesFrequently` cho đồng hồ | SwiftUI Accessibility |
| Previews | `#Preview` + traits `.fixedLayout`; Xcode 27 có Resizable Canvas, override Contrast/Control Borders | Xcode 27 release notes – Previews |

Chưa làm trong lần này (cần quyết định riêng): chuyển `WorkoutStore` sang
`@Observable`, bật Swift 6 language mode / default MainActor isolation, và token tối.

## Bản đồ nguồn

- `Shared/BamDesign.swift`: **nguồn token duy nhất**, dùng chung cho app và Live
  Activity. Gồm `BamColor`, `WorkoutPhaseKind.colors`, `BamSpace`, `BamRadius`,
  `BamLayout`, `BamMotion`, `BamFont` và `.bamFont(_:)`.
- `Shared/Workout.swift`: `WorkoutPhaseKind` (nhãn, câu phụ) và nội dung chữ dùng
  chung (`repSetDescription`, `nextDescription`, `structureDescription`). Có test trong `Tests/main.swift`.
- `BamGio/DesignSystem/BamComponents.swift`: component dùng chung.
- `BamGio/DesignSystem/BamCatalog.swift`: catalog trong Xcode Previews.
- `BamGio/Screens/`: màn hình. Mỗi màn nhận giá trị + callback, không đọc store.
- `BamGio/BamGioApp.swift`: `ContentView` nối `WorkoutStore` với màn hình.

## Token

| PWA (`styles.css`) | iOS |
| --- | --- |
| `--color-bg #FFFFFF` | `BamColor.background` |
| `--color-surface #F1F4FA` | `BamColor.surface` |
| `--color-text #202422` / `--color-text-secondary #535B59` | `BamColor.text` / `.textSecondary` |
| `--color-action #0B57D0` / `-pressed #0842A0` / `--color-on-action` | `BamColor.action` / `.actionPressed` / `.onAction` |
| `--color-metric #97EEE3` / `--color-on-metric #004D47` | `BamColor.metric` / `.onMetric` |
| `--color-border #E2E7EE` / `--color-track #DCE4E8` | `BamColor.border` / `.track` |
| `--color-phase-*` / `--color-phase-*-soft` | `WorkoutPhaseKind.colors.main` / `.soft` |
| `--space-1…8` | `BamSpace.s1…s8` |
| `--radius-control 16` / `--radius-card 28` / `--radius-pill` | `BamRadius.control` / `.card` / `Capsule()` |
| `--duration-press 120ms` / `--duration-state 180ms` | `BamMotion.press` / `.state` |
| `--text-title 26`, `--text-group 20`, `--text-metric 34`, `--text-countdown 96/64`… | `BamFont.title`, `.group`, `.metric`, `.countdown` / `.countdownMinutes`… |

Font hệ thống SF Pro (không `.rounded`), số `monospacedDigit()`. Không cài font ngoài.

`--color-status-bar` và dải tối trên status bar là cách xử lý riêng của PWA
(`black-translucent`), **không** chuyển sang iOS.

## Component

| Component | Dùng cho |
| --- | --- |
| `BamScreenContent` | Khung mọi màn hình: tối đa 448pt, lề 20pt (16pt khi rộng < 375pt) |
| `BamGroup(title:note:)` | Nhóm có tiêu đề + thẻ trắng bo 28; tự kẻ đường giữa các hàng |
| `BamFieldRow(title:hint:)` | Hàng nhãn/gợi ý + điều khiển; xuống dòng khi chữ trợ năng hoặc thẻ < 300pt |
| `BamNumberStepper` | Ô số sửa trực tiếp + nút −/+ 48pt nhấn giữ; giữ bản nháp tới khi rời ô |
| `BamMetricCard` | Thẻ số liệu mint |
| `BamPillButtonStyle(.primary / .secondary)` | Nút pill 56pt (CTA, Tập lại, Cài đặt) |
| `BamIconButtonStyle(diameter:)` | Nút tròn biểu tượng 48/56pt |
| `BamSessionControl` | Nút điều khiển buổi tập kèm nhãn; `isPrimary` cho nút 80pt |
| `BamPhaseBadge`, `BamStatusPill(tone:)`, `BamNotice` | Nhãn pha, nhãn trạng thái, thông báo lỗi/quyền |
| `BamPhaseTimeline`, `BamPhaseLegend`, `BamProgressRing` | Timeline buổi tập, chú giải, vòng tiến độ pha |
| `TickMuteButton`, `TickVolumeRow` | Âm thanh tiếng tích (riêng iOS) |

Hợp đồng component:

- Component nhận giá trị/`Binding` và closure. Không đọc `WorkoutStore`, không ghi
  `UserDefaults`, không gọi HealthKit/ActivityKit.
- Không viết hex, cỡ chữ, khoảng cách hoặc bán kính rời trong view. Thiếu thì thêm
  token vào `BamDesign.swift` trước.
- Màu luôn đi kèm chữ hoặc biểu tượng (badge pha, chú giải, nhãn trạng thái).
- Nút vô hiệu hóa có opacity 0.4; nhấn thu nhỏ 0.98 trừ khi bật Giảm chuyển động.
- Vùng chạm ≥ 48pt. Mọi nút chỉ có biểu tượng phải có `accessibilityLabel` tiếng Việt.
- Chữ trợ năng: hàng xếp dọc, vòng tiến độ đổi thành thẻ viền màu pha, cụm nút xuống
  dòng. Không cắt bớt nội dung.

## Live Activity

- Màn hình khoá: nền `BamColor.background`, badge pha `main/soft`, thanh tiến độ màu pha.
- Dynamic Island luôn có nền đen: chữ trắng, nhấn bằng màu `soft` của pha (màu `main`
  không đủ tương phản trên nền đen).
- Vẫn chỉ cập nhật ActivityKit khi đổi pha hoặc khi người dùng điều khiển (xem `AGENTS.md`).

## Icon app

- Icon hiện tại: phương án **Đếm ngược mint** — nền `BamColor.metric`, vòng tiến độ và
  số `30` màu `BamColor.onMetric`, giống `BamMetricCard` phóng to.
- Mọi phương án vẽ bằng SwiftUI trong `scripts/render-app-icons.swift`, chỉ dùng token
  của `Shared/BamDesign.swift`, nên đổi token thì chạy lại là icon theo. Ảnh 1024 đục
  (không kênh alpha), iOS tự bo góc.
- `scripts/render-app-icons.sh` xuất ảnh so sánh vào `design/app-icons/`;
  `scripts/render-app-icons.sh --install <phương án>` ghi đủ cỡ vào `AppIcon.appiconset`.
  Phương án: `phase-ring`, `mint-countdown`, `action-blue`, `timeline`, `stopwatch`, `night-ring`.
- Chưa có biến thể tối/tô màu (dark/tinted) của iOS; hệ thống tự làm tối icon sáng.

## Khác biệt có chủ đích so với PWA

- **Kết thúc** (có xác nhận; khi bật "Save to Health" thì chọn lưu vào Sức khỏe hoặc không lưu) thay cho **Đặt lại**. Không có nút
  quay về Cài đặt khi đang tập vì phiên HealthKit đang chạy.
- Nhãn trạng thái phiên (đang chạy/tạm dừng) thay cho nhãn giữ sáng màn hình.
- Thiết bị: thanh âm lượng tiếng tích, công tắc "Keep screen on" (giữ sáng khi đang
  tập và app đang mở, mặc định bật) và công tắc "Save to Health" (mặc định bật; tắt
  thì phiên HealthKit vẫn chạy để giữ app chạy nền nhưng buổi tập bị huỷ, không ghi
  vào Sức khỏe); không có công tắc trộn nhạc vì audio luôn `mixWithOthers`.
- Giao diện viết tiếng Anh (từ 21/10/2026); "rep" chứa nhiều "set" (hiệp) như PWA.
- **Rep/hiệp khi nghỉ:** màn hình app theo PWA (hiển thị hiệp *sắp* tập, khớp dòng
  "Tiếp theo"). Live Activity vẫn hiển thị hiệp *vừa xong*, như test hiện có
  `Between-rep rest retains completed rep`. Cần quyết định có thống nhất hay không.

## Quy trình cho màn hình mới

1. Chốt mục đích, dữ liệu, hành động chính, mọi trạng thái (rỗng, lỗi, đang tải,
   tạm dừng, hoàn thành) và phần khác với PWA. Nếu PWA đã có màn tương ứng, ghi
   nhánh + SHA nguồn vào `docs/pwa-parity.md`.
2. Tạo `BamGio/Screens/<Tên>View.swift`. View nhận giá trị + callback; `ContentView`
   (hoặc coordinator) nối với store. Logic thời gian/nghiệp vụ không nằm trong view.
3. Dựng bằng `BamScreenContent` + component có sẵn. Nền màn hình: `surface` cho màn
   cấu hình/danh sách (thẻ `background` bên trên), `background` cho màn tập trung.
   Một hành động chính, đặt trong `safeAreaBar(edge: .bottom)` với `BamPillButtonStyle`.
4. Chỉ thêm component khi component hiện có không đáp ứng. Thêm vào `BamComponents.swift`
   kèm một mục trong `BamCatalog.swift`.
5. Thêm `#Preview` cho mọi trạng thái, ở chiều rộng 320, 390 và 430, và với
   `.environment(\.dynamicTypeSize, .accessibility3)`.
6. Kiểm tra: không tràn ngang; chữ trợ năng; VoiceOver đọc nhãn/heading, không đọc
   từng giây; Giảm chuyển động; Tăng tương phản (override trong canvas Xcode 27);
   vùng chạm ≥ 48pt; đổi kích thước cửa sổ (iPhone Mirroring/iPad).
7. Build app + extension và chạy test logic theo `README.md`. Ghi rõ phần chưa kiểm
   tra trên iPhone thật.
