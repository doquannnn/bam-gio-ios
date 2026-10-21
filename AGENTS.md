# AGENTS.md

Hướng dẫn chính cho Codex khi làm việc trong repo iOS này. `CLAUDE.md` tương thích
và trỏ về tài liệu này.

## Phạm vi

- SwiftUI app iPhone iOS 26+ và WidgetKit/ActivityKit extension.
- Mở `BamGio.xcodeproj`, scheme `BamGio`. Không thêm dependency ngoài.
- PWA là repo riêng `doquannnn/bam-gio-tap-luyen`; cách ghi nguồn chuyển tính năng
  nằm ở `docs/pwa-parity.md`.

## Quy tắc kỹ thuật

- Đồng hồ tính từ mốc `Date`, không cộng dồn tick. Khi app bị throttle/đưa nền,
  khôi phục đúng thời gian từ mốc đã lưu.
- Chỉ cập nhật ActivityKit khi đổi pha hoặc người dùng điều khiển; không gửi mỗi
  giây. Dữ liệu quá hạn phải báo mở app, không trình bày pha cũ như hiện tại.
- Chỉ xin quyền HealthKit cần thiết để ghi Buổi tập. Không đọc dữ liệu sức khoẻ.
- Giữ iOS-only behavior trong native app; không giả định tùy chọn PWA có cùng
  ngữ nghĩa trên iOS.
- Chuỗi giao diện (kể cả Live Activity, thông báo lỗi, Info.plist) viết tiếng Anh;
  tên app "Bấm Giờ" giữ nguyên. Comment/tài liệu vẫn tiếng Việt. Giữ accessibility
  labels và hỗ trợ cỡ chữ lớn.
- Khi buổi tập chạy, audio engine + vòng lặp im lặng phải chạy liên tục (kể cả âm
  lượng tích = 0) để app còn được chạy nền và đổi pha trên Island; đổi pha chỉ lên
  lịch lại tiếng tích, không dừng/khởi động lại engine.
- Không cài thư viện ngoài để build hoặc test.

## Design system

- Mọi giao diện theo `docs/ios-ui-foundation.md`. Token (màu, chữ, khoảng cách,
  bo góc, chuyển động) chỉ khai báo trong `Shared/BamDesign.swift`; view không tự
  viết hex, cỡ chữ hoặc bán kính. Chữ dùng `.bamFont(_:)` để theo Dynamic Type.
- Dùng component trong `BamGio/DesignSystem/BamComponents.swift` trước khi tạo mới;
  component mới phải có mục trong `BamCatalog.swift`.
- Màn hình nằm trong `BamGio/Screens/`, nhận giá trị + callback, không đọc
  `WorkoutStore` trực tiếp. Mỗi trạng thái có `#Preview` ở 320/390/430pt và chữ trợ năng.
- Vùng chạm ≥ 48pt; màu pha luôn đi kèm chữ/biểu tượng; tôn trọng Giảm chuyển động.
- Nguồn thiết kế là repo PWA (`src/styles.css`, `design/`). Khi PWA đổi thiết kế,
  cập nhật token/component và ghi SHA mới vào `docs/pwa-parity.md`.

## Kiểm tra trước khi commit

Không dùng iOS Simulator (kể cả panel simulator của Claude Desktop): máy không đủ
cấu hình. Chạy thử giao diện và hành vi bằng cách cài lên iPhone thật.

Chạy lệnh build app và extension cùng test logic Swift trong `README.md`. Hành vi
HealthKit, âm thanh nền, Live Activity, Dynamic Island, màn hình khoá và font lớn
cần xác nhận trên iPhone thật trước khi phát hành; ghi rõ phần chưa kiểm tra.

Khi chuyển hành vi từ PWA, ghi nhánh và SHA nguồn đầy đủ vào
`docs/pwa-parity.md` và PR/commit iOS.

## Quan hệ với repo PWA

Không push lên `main` của repo PWA nếu người dùng chưa yêu cầu rõ ràng. Push đó
kích hoạt production deploy Netlify.
