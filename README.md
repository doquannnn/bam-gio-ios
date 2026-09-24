# Bấm Giờ — iOS native

SwiftUI app + WidgetKit/ActivityKit extension, iPhone iOS 17 trở lên. Không dùng
dependency ngoài. Mở `BamGio.xcodeproj`, chọn scheme **BamGio**.

## Phạm vi hiện tại

- Cấu trúc và cài đặt giống PWA: chuẩn bị → rep → hiệp → nghỉ.
- Bắt đầu, tạm dừng, tiếp tục, bỏ qua pha và kết thúc.
- Live Activity đếm ngược **toàn buổi** trên màn hình khoá và Dynamic Island.
  Dynamic Island chỉ có trên iPhone hỗ trợ; máy khác vẫn có màn hình khoá.
- Đồng hồ hệ thống `Text(timerInterval:)` tiếp tục hiển thị khi app xuống nền.
  Không dùng vòng lặp chạy nền, âm thanh câm hay yêu cầu giữ màn hình sáng.
- Lưu phiên native bằng Codable/UserDefaults và mốc Date; mở lại app khôi phục
  đúng pha và thời gian, kể cả khi không có tick nào trong thời gian ở nền.
- Chạm Live Activity để mở app điều khiển. Các nút điều khiển hiện nằm trong app.

Đây là bản native đầu tiên, chưa chuyển âm thanh/haptic và tuỳ chọn trộn nhạc của
PWA. Cài đặt PWA không tự chuyển sang app native.

## Giới hạn hệ thống cần biết

Khoá màn hình bằng nút sườn không phải tắt nguồn. Tắt hẳn hoặc khởi động lại điện
thoại không duy trì Live Activity. Khi vào lại app, phiên lưu sẽ tính lại theo giờ.

Live Activity không hiển thị tên pha hiện tại vì iOS có thể treo app ở nền và
không bảo đảm cập nhật đúng từng ranh giới tập/nghỉ. Đồng hồ toàn buổi vẫn tự đếm.
Khi hết giờ ở nền, đồng hồ dừng ở 0; Live Activity được kết thúc khi app hoạt động
lại. Không cam kết tự biến mất đúng giây cuối nếu app bị treo nền/force quit.
Người dùng hoặc iOS có thể loại bỏ Live Activity. ActivityKit giới hạn một phiên
Live Activity trong 8 giờ; app báo khi buổi tập vượt giới hạn này.

Không dùng BackgroundTasks để giả định có thể được đánh thức đúng từng giây.
Nếu sau này cần đổi pha ngoài app, phải thiết kế riêng, đánh giá AlarmKit hoặc
APNs và các giới hạn offline, độ trễ, quyền, ngân sách cập nhật.

Tài liệu Apple:
- https://developer.apple.com/documentation/activitykit/displaying-live-data-with-live-activities
- https://developer.apple.com/documentation/widgetkit/displaying-dynamic-dates

## Build và test

```sh
xcodebuild -project ios/BamGio.xcodeproj -scheme BamGio \
  -sdk iphonesimulator -derivedDataPath /tmp/bamgio-native-build \
  CODE_SIGNING_ALLOWED=NO build
xcrun swiftc -module-cache-path /tmp/bamgio-swift-cache \
  ios/Shared/Workout.swift ios/Tests/main.swift -o /tmp/bamgio-native-tests
/tmp/bamgio-native-tests
npm test
npm run stamp
```

Chạy máy thật: chọn Apple Development Team cho **cả hai target**, chọn iPhone rồi
Run. Bundle ID đang dùng `com.doquan.bamgio.native` và
`com.doquan.bamgio.native.activity`; đổi đồng bộ nếu Team yêu cầu. Chưa cấu hình
Team, chứng chỉ phát hành, App Store icon hoặc phân phối TestFlight/App Store.

## Checklist máy thật trước khi phát hành

1. Bật Live Activities cho app, bắt đầu buổi tập, khoá màn hình và kiểm tra đếm
   ngược toàn buổi vẫn giảm; mở app kiểm tra đúng pha.
2. Về Home, mở app khác: kiểm tra Island compact, nhấn giữ expanded, chạm mở app.
3. Tạm dừng: đếm ngược đứng yên trên cả hai bề mặt. Tiếp tục/bỏ qua pha: mốc kết
   thúc cập nhật. Kết thúc: Live Activity biến mất.
4. Để buổi ngắn hết ở nền: timer dừng ở 0; vào app thấy hoàn thành và dọn Activity.
5. Tắt quyền Live Activity: app báo rõ nhưng bộ đếm vẫn chạy.
6. Force quit/mở lại, màn hình Always On, tiết kiệm pin và font lớn: kiểm tra trên
   thiết bị thật; Simulator không thay thế được kiểm tra hành vi nền của iOS.

Thư mục `ios/` độc lập với Netlify; không push/deploy web để cài bản native.

## Kết quả kiểm tra ban đầu

- Test logic Swift đạt: lịch, ranh giới pha, xuống nền không tick, pause/resume,
  bỏ qua pha, khôi phục phiên và hoàn thành.
- 188 test PWA đạt; build và stamp không làm thay đổi nội dung deploy web.
- Debug app + extension build thành công cho iOS Simulator bằng Xcode 27.
- Release app + extension build thành công cho iPhone arm64 (chưa ký).
- Cài và launch thành công trên iPhone 18 Pro Simulator, đã xem ảnh giao diện.
- Chưa xác nhận thao tác Live Activity/Dynamic Island hoặc khoá màn hình trên
  thiết bị thật. Máy hiện tại có dịch vụ Simulator nhưng thiếu ứng dụng Simulator
  trong `Xcode.app/Contents/Developer/Applications`, nên chưa thao tác UI trực tiếp.
