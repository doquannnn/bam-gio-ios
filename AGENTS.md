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
- Chuỗi giao diện viết tiếng Việt. Giữ accessibility labels và hỗ trợ cỡ chữ lớn.
- Không cài thư viện ngoài để build hoặc test.

## Kiểm tra trước khi commit

Chạy lệnh build app và extension cùng test logic Swift trong `README.md`. Hành vi
HealthKit, âm thanh nền, Live Activity, Dynamic Island, màn hình khoá và font lớn
cần xác nhận trên iPhone thật trước khi phát hành; ghi rõ phần chưa kiểm tra.

Khi chuyển hành vi từ PWA, ghi nhánh và SHA nguồn đầy đủ vào
`docs/pwa-parity.md` và PR/commit iOS.

## Quan hệ với repo PWA

Không push lên `main` của repo PWA nếu người dùng chưa yêu cầu rõ ràng. Push đó
kích hoạt production deploy Netlify.
