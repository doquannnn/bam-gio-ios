# Theo dõi tính năng PWA ↔ iOS

Nguồn PWA chuẩn: [`doquannnn/bam-gio-tap-luyen`](https://github.com/doquannnn/bam-gio-tap-luyen), nhánh `main`.
iOS là ứng dụng SwiftUI độc lập; mỗi lần chuyển tính năng cần ghi nguồn PWA cụ thể
để biết native đang theo hành vi nào.

## Quy ước

1. Khi phát triển trên nhánh PWA, ghi đúng tên nhánh và SHA commit chứa hành vi.
   Nếu nhánh chưa merge, vẫn có thể chuyển tính năng nhưng không ghi là đã đồng bộ
   với `main`.
2. Trong PR/commit iOS, ghi `PWA source: <branch>@<full SHA>`, tóm tắt hành vi đã
   chuyển và các trường hợp cần retest.
3. Triển khai lại hành vi bằng SwiftUI/HealthKit/ActivityKit. Mã web và cài đặt
   localStorage không tự chuyển thành mã native.
4. Đánh dấu trạng thái riêng: chưa chuyển, đang chuyển, đã build, đã kiểm tra trên
   iPhone thật. Build thành công không thay thế kiểm tra chạy nền, khoá màn hình,
   âm thanh, Live Activity hoặc VoiceOver trên thiết bị.
5. Nếu một tính năng PWA thay đổi sau khi đã chuyển, tạo dòng theo dõi mới trỏ tới
   SHA mới; không sửa nguồn cũ để làm mất dấu phiên bản đã triển khai.

## Mốc ban đầu

| Phần | Nhánh PWA | SHA nguồn | iOS | Trạng thái |
| --- | --- | --- | --- | --- |
| Hệ giao diện PWA và hành vi cài đặt/bộ đếm | `main` | `cbc6a02e270a07bae636ef4b44bb9e53a2a341ac` | Bản SwiftUI nhập ban đầu; giao diện native được chuyển ở commit cục bộ PWA `e674c14be80fa1dcf96f2033d0385301d8a9e082` | Đã build; chờ retest trực quan trên iPhone |

Bảng tiếp tục được cập nhật theo từng tính năng. Có thể thêm cột PR/commit native và
ngày kiểm tra thiết bị khi có kết quả.
