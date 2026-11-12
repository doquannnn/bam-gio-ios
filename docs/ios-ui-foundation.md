# Nền tảng giao diện iOS BamGio

Ngày kiểm tra: **07/10/2026**. Phạm vi: app SwiftUI và Live Activity, iOS 26+,
build bằng **Xcode 27.0 (27A266a), Swift 6.4, SDK iOS 27.0**.

## Hệ thiết kế: Apple iPhone Duo + Liquid Glass (12/11/2026)

Nguồn: Refero Styles, style **Apple iPhone Duo**
(<https://styles.refero.design/style/a73148b9-449b-42cd-9f38-86ef694f500e>), chọn vì
đơn giản nhất và cùng ngôn ngữ với Liquid Glass: nền trắng/xám nhạt phẳng, chữ SF Pro
màu mực, **một** màu xanh nhấn, thẻ bo 28, nút pill, không bóng đổ, không gradient.
Nội dung trung tính như vậy để kính của lớp điều khiển là thứ duy nhất có chiều sâu.

Quy tắc hai lớp:

- **Lớp nội dung (phẳng):** nền `background`/`surface`, `BamGroup`, `BamMetricCard`,
  hàng, ô số và nút −/+ trong thẻ (`control`), badge pha, nhãn trạng thái, timeline, vòng.
- **Lớp điều khiển (Liquid Glass, `BamGlass`):** `BamPillButtonStyle`,
  `BamIconButtonStyle(surface: .glass)`, `BamPrimaryControlStyle`, thanh nút dưới
  `safeAreaBar` (không nền đặc, hệ thống tự làm mờ mép cuộn). Hành động chính dùng kính
  nhuộm `action`; nút phụ dùng kính trong. Cụm nút kính đặt trong `GlassEffectContainer`.
- Kính `interactive` tự lo hiệu ứng nhấn; Giảm chuyển động, Giảm trong suốt và Tăng
  tương phản do hệ thống xử lý, không tự vẽ lại.
- Màu pha (Chuẩn bị/Tập/Nghỉ) là màu ngữ nghĩa, giữ nguyên; xanh `action` chỉ làm màu
  nhuộm kính và tint công tắc/thanh trượt, chữ xanh trên nền sáng dùng `link`.

Chưa kiểm tra trên iPhone thật: độ rõ của kính trên nền trắng, chữ trắng trên kính
nhuộm xanh khi Tăng tương phản/Giảm trong suốt, bố cục sau khi tăng cỡ chữ 16→17, 20→21,
26→28. Live Activity chỉ đổi token, màn hình khoá vẫn nền trắng đặc.

## Nguồn hành vi và nội dung (PWA)

Repo PWA `doquannnn/bam-gio-tap-luyen`, nhánh `main`, commit
`d22c7477d7117b2894a0bd04df41a2d7dfe20b2a` (*Build reusable PWA UI foundation and
integrate redesign*). Gồm `src/styles.css` (token), `src/js/theme.js` (nhãn pha),
`docs/pwa-ui-foundation.md` (hợp đồng component) và ảnh duyệt trong `design/ui/`
và `design/pwa-redesign/`. PWA là nguồn bố cục, hành vi và màu pha; màu vai trò, chữ
và bề mặt nút của iOS theo hệ thiết kế ở trên.

## Nghiên cứu nền tảng và quyết định

| Hạng mục | Áp dụng trong BamGio | Nguồn |
| --- | --- | --- |
| Xcode 27 / Swift 6.4 / SDK iOS 27 | Build và test bằng Xcode 27. Deployment target giữ iOS 26 | [Xcode 27 release notes](https://developer.apple.com/documentation/xcode-release-notes/xcode-27-release-notes) |
| Launch screen bắt buộc khi build bằng SDK 27 | `Info.plist` đã có `UILaunchScreen` | [iOS 27 release notes – UIKit](https://developer.apple.com/documentation/ios-ipados-release-notes/ios-ipados-27-release-notes) |
| `@State` thành macro, khởi tạo lười | Chỉ dùng `@State` cho giá trị cục bộ của view; không vừa gán mặc định vừa gán trong `init` | [What's new in SwiftUI (WWDC26)](https://developer.apple.com/videos/play/wwdc2026/269/), [TN3211](https://developer.apple.com/documentation/Technotes/tn3211-resolving-swiftUI-source-incompatibilities-for-state-and-contentbuilder) |
| `ContentBuilder` thay `ViewBuilder` | Giữ `@ViewBuilder` vì vẫn tương thích. Khi thêm builder mới có thể dùng `@ContentBuilder` để type-check nhanh hơn | WWDC26 #269 |
| App iPhone có thể đổi kích thước (iPhone Mirroring, iPad) | Bố cục theo kích thước thật, không theo model máy: `BamScreenContent` giới hạn 448pt, lề 16/20 theo chiều rộng | WWDC26 #269, iOS 27 release notes |
| Liquid Glass bản 2027 (độ trong do người dùng chỉnh) | Glass chỉ dành cho lớp điều khiển: nút hành động, nút điều khiển buổi tập, nút biểu tượng nổi dùng `glassEffect` qua `BamGlass`. Thanh nút dưới dùng `safeAreaBar` không nền đặc để có scroll edge effect của hệ thống | WWDC26 #269, tài liệu Liquid Glass của Xcode |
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

| Nguồn | iOS |
| --- | --- |
| Gallery White `#FFFFFF` | `BamColor.background` |
| Studio Mist `#F5F5F7` | `BamColor.surface` |
| Control Gray `#E6E6E8` | `BamColor.control` / `.track` |
| Ink `#1D1D1F` / Slate `#707070` | `BamColor.text` / `.textSecondary` |
| Pricing Blue `#0071E3` / trắng | `BamColor.action` / `.onAction` |
| Apple Blue `#0066CC` | `BamColor.link` (chữ xanh, pha Nghỉ hiệp) |
| Hairline Silver `#D6D6D6` | `BamColor.border` |
| Kính trong / kính nhuộm `action` | `BamGlass.control` / `BamGlass.action` |
| `#97EEE3` / `#004D47` (chỉ icon app) | `BamColor.metric` / `.onMetric` |
| PWA `--color-phase-*` / `--color-phase-*-soft` | `WorkoutPhaseKind.colors.main` / `.soft` |
| `--space-1…8` | `BamSpace.s1…s8` |
| `--radius-control 16` / `--radius-card 28` / `--radius-pill` | `BamRadius.control` / `.card` / `Capsule()` |
| `--duration-press 120ms` / `--duration-state 180ms` | `BamMotion.press` / `.state` |
| Thang chữ Apple 12/14/17/21/28; số 34, đếm ngược 96/64 semibold | `BamFont.caption`…`.title`, `.metric`, `.countdown` / `.countdownMinutes` |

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
| `BamMetricCard` | Thẻ số liệu trắng phẳng |
| `BamPillButtonStyle(.primary / .secondary)` | Nút pill kính 56pt (CTA, Tập lại, Cài đặt) |
| `BamIconButtonStyle(diameter:surface:)` | Nút tròn biểu tượng 48/56pt; `.glass` khi nổi, `.fill` khi nằm trong thẻ |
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
- Nút vô hiệu hóa có opacity 0.4; hiệu ứng nhấn là của kính `interactive` (nút phẳng
  trong thẻ đổi nền sang `border` khi nhấn).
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
  số `30` màu `BamColor.onMetric` (hai token này chỉ còn dùng cho icon; chưa vẽ lại icon
  theo hệ thiết kế mới).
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
   Một hành động chính, đặt trong `safeAreaBar(edge: .bottom)` với `BamPillButtonStyle`,
   không thêm nền đặc cho thanh.
4. Chỉ thêm component khi component hiện có không đáp ứng. Thêm vào `BamComponents.swift`
   kèm một mục trong `BamCatalog.swift`.
5. Thêm `#Preview` cho mọi trạng thái, ở chiều rộng 320, 390 và 430, và với
   `.environment(\.dynamicTypeSize, .accessibility3)`.
6. Kiểm tra: không tràn ngang; chữ trợ năng; VoiceOver đọc nhãn/heading, không đọc
   từng giây; Giảm chuyển động; Tăng tương phản (override trong canvas Xcode 27);
   vùng chạm ≥ 48pt; đổi kích thước cửa sổ (iPhone Mirroring/iPad).
7. Build app + extension và chạy test logic theo `README.md`. Ghi rõ phần chưa kiểm
   tra trên iPhone thật.
