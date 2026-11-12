# Nền tảng giao diện iOS BamGio

Ngày kiểm tra: **07/10/2026**. Phạm vi: app SwiftUI và Live Activity, iOS 26+,
build bằng **Xcode 27.0 (27A266a), Swift 6.4, SDK iOS 27.0**.

## Hệ thiết kế: Fitness tối + Liquid Glass (12/11/2026)

Nguồn: app **Fitness** của Apple trên iOS 26 (ảnh chụp màn Summary, Fitness+,
Sharing, What's New do người dùng cung cấp). Thay cho style "Apple iPhone Duo" sáng
trước đó. Đặc điểm lấy sang: nền **đen tuyền**, thẻ xám đậm `#1C1C1E` phẳng bo 28,
**một** màu nhấn lime `#A6FF00` (nút chính chữ đen, công tắc, chữ liên kết), tiêu đề
SF Pro **đậm** (tiêu đề lớn 34 như "Summary", tiêu đề nhóm 22), số liệu **SF Pro
Rounded** đậm và tô màu (như "298", "0:08"), vòng tiến độ dày có rãnh màu pha tối như
vòng Move. Không bóng đổ, không gradient; kính của lớp điều khiển là thứ duy nhất có
chiều sâu. App ép `preferredColorScheme(.dark)` để điều khiển hệ thống, bàn phím,
hộp thoại và kính render tối.

Quy tắc hai lớp:

- **Lớp nội dung (phẳng):** nền `background`/`surface`, `BamGroup`, `BamMetricCard`,
  hàng, ô số và nút −/+ trong thẻ (`control`), badge pha, nhãn trạng thái, timeline, vòng.
- **Lớp điều khiển (Liquid Glass, `BamGlass`):** `BamPillButtonStyle`,
  `BamIconButtonStyle(surface: .glass)`, `BamPrimaryControlStyle`, thanh nút dưới
  `safeAreaBar` (không nền đặc, hệ thống tự làm mờ mép cuộn). Hành động chính dùng kính
  nhuộm `action`; nút phụ dùng kính trong. Cụm nút kính đặt trong `GlassEffectContainer`.
- Kính `interactive` tự lo hiệu ứng nhấn; Giảm chuyển động, Giảm trong suốt và Tăng
  tương phản do hệ thống xử lý, không tự vẽ lại.
- Màu pha: Chuẩn bị cam, Tập lime (trùng `action`, như vòng Exercise), Nghỉ hiệp xanh
  lơ, Nghỉ rep tím. `main` sáng dùng trên nền tối; `soft` là bản tối làm nền badge và
  rãnh vòng. Lime `action` là màu nhuộm kính và tint công tắc/thanh trượt; chữ lime dùng `link`.
- Chuyển động: kính `interactive` co giãn khi nhấn; nút Tạm dừng/Tiếp tục đổi biểu
  tượng bằng `symbolEffect(.replace)`; chuyển Cài đặt ↔ Đang tập dùng lò xo
  `BamMotion.glass`. Giảm chuyển động tắt lò xo.

Chưa kiểm tra trên iPhone thật: độ rõ của kính tối trên nền đen, chữ đen trên kính
nhuộm lime khi Tăng tương phản/Giảm trong suốt, bố cục với số Rounded 96pt và vòng
dày 20pt ở màn 320pt, Live Activity nền đen trên màn hình khoá.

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
`@Observable`, bật Swift 6 language mode / default MainActor isolation, và token sáng
(app hiện chỉ có giao diện tối).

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
| Đen `#000000` (nền Fitness) | `BamColor.background` (mọi màn hình) |
| Thẻ `#1C1C1E` | `BamColor.surface` (thẻ, nhóm, thẻ số liệu) |
| Điều khiển `#2C2C2E` | `BamColor.control` / `.track` |
| Trắng / `#8E8E93` | `BamColor.text` / `.textSecondary` (không đặt chữ phụ trên `control`) |
| Lime `#A6FF00` / đen | `BamColor.action` / `.onAction` |
| Lime `#A6FF00` | `BamColor.link` (chữ nhấn trên nền tối) |
| `#38383A` | `BamColor.border` |
| Cam `#FF9F0A`, lime, xanh lơ `#1FC6FF`, tím `#A98BFF` + bản tối | `WorkoutPhaseKind.colors.main` / `.soft` |
| Kính tối trong / kính nhuộm lime | `BamGlass.control` / `BamGlass.action` |
| `#97EEE3` / `#004D47` (chỉ icon app) | `BamColor.metric` / `.onMetric` |
| `--space-1…8` | `BamSpace.s1…s8` |
| `--radius-control 16` / `--radius-card 28` / `--radius-pill` | `BamRadius.control` / `.card` / `Capsule()` |
| `--duration-press 120ms` / `--duration-state 180ms`; lò xo 0.42s | `BamMotion.press` / `.state` / `.glass` |
| Chữ 12/13/15/17; nhóm 22 bold; tiêu đề 34 bold; số Rounded 21/28/30/36, đếm ngược 96/64 bold | `BamFont.caption`…`.title`, `.metric`, `.countdown` / `.countdownMinutes` |
| Vòng tiến độ dày 20pt | `BamLayout.ringLineWidth` |

Chữ: SF Pro cho tiêu đề và nhãn; số liệu dùng `BamFont.design = .rounded` (SF Pro
Rounded hệ thống) kèm `monospacedDigit()`. Không cài font ngoài.

`--color-status-bar` và dải tối trên status bar là cách xử lý riêng của PWA
(`black-translucent`), **không** chuyển sang iOS.

## Component

| Component | Dùng cho |
| --- | --- |
| `BamScreenContent` | Khung mọi màn hình: tối đa 448pt, lề 20pt (16pt khi rộng < 375pt) |
| `BamGroup(title:note:)` | Nhóm có tiêu đề + thẻ trắng bo 28; tự kẻ đường giữa các hàng |
| `BamFieldRow(title:hint:)` | Hàng nhãn/gợi ý + điều khiển; xuống dòng khi chữ trợ năng hoặc thẻ < 300pt |
| `BamNumberStepper` | Ô số sửa trực tiếp + nút −/+ 48pt nhấn giữ; giữ bản nháp tới khi rời ô |
| `BamMetricCard(tint:)` | Thẻ số liệu xám phẳng, tiêu đề đậm trắng, số Rounded tô màu |
| `BamPillButtonStyle(.primary / .secondary)` | Nút pill kính 56pt (CTA, Tập lại, Cài đặt) |
| `BamIconButtonStyle(diameter:surface:)` | Nút tròn biểu tượng 48/56pt; `.glass` khi nổi, `.fill` khi nằm trong thẻ |
| `BamSessionControl` | Nút điều khiển buổi tập kèm nhãn; `isPrimary` cho nút 80pt |
| `BamPhaseBadge`, `BamStatusPill(tone:)`, `BamNotice` | Nhãn pha, nhãn trạng thái, thông báo lỗi/quyền |
| `BamPhaseTimeline`, `BamPhaseLegend`, `BamProgressRing(track:)` | Timeline buổi tập, chú giải, vòng tiến độ pha (rãnh màu `soft` của pha) |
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

- Màn hình khoá: nền đen `BamColor.background`, chữ trắng, badge pha `main/soft`,
  thanh tiến độ màu `main`, số đếm SF Pro Rounded.
- Dynamic Island nền đen: chữ trắng, tên pha và nhấn bằng màu `main` của pha.
- Vẫn chỉ cập nhật ActivityKit khi đổi pha hoặc khi người dùng điều khiển (xem `AGENTS.md`).

## Icon app

- Icon hiện tại: phương án **Fitness đếm ngược** (`fitness-countdown`, 12/11/2026) —
  nền đen `BamColor.background`, vòng dày theo kiểu vòng Activity: khúc cam (pha Chuẩn
  bị) từ 12 giờ, khúc lime (pha Tập), phần còn lại là rãnh `soft` tối; giữa là số `30`
  SF Pro Rounded đậm màu lime. Biến thể `fitness-play` thay số bằng nút phát cam.
- Mọi phương án vẽ bằng SwiftUI trong `scripts/render-app-icons.swift`, chỉ dùng token
  của `Shared/BamDesign.swift`, nên đổi token thì chạy lại là icon theo. Ảnh 1024 đục
  (không kênh alpha), iOS tự bo góc.
- `scripts/render-app-icons.sh` xuất ảnh so sánh vào `design/app-icons/`;
  `scripts/render-app-icons.sh --install <phương án>` ghi đủ cỡ vào `AppIcon.appiconset`.
  Phương án: `phase-ring`, `mint-countdown`, `action-blue`, `timeline`, `stopwatch`, `night-ring`,
  `fitness-countdown`, `fitness-play`. Các phương án cũ vẽ cho bảng màu sáng trước đây.
- Chưa có biến thể tối/tô màu (dark/tinted) của iOS; icon đã nền đen nên chế độ tối gần như không đổi.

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
3. Dựng bằng `BamScreenContent` + component có sẵn. Nền màn hình luôn `background`
   (đen); thẻ và nhóm dùng `surface`.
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
