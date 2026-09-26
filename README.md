# Bấm Giờ — iOS native

SwiftUI app + WidgetKit/ActivityKit extension, iPhone iOS 26 trở lên. Không dùng
dependency ngoài. Mở `BamGio.xcodeproj`, chọn scheme **BamGio**.

## Phạm vi hiện tại

- Cấu trúc và cài đặt giống PWA: chuẩn bị → rep → hiệp → nghỉ.
- Bắt đầu, tạm dừng, tiếp tục, bỏ qua pha và kết thúc.
- Live Activity hiển thị **rep/hiệp**, **thời gian còn lại từng pha** và thanh
  tiến độ toàn buổi trên màn hình khoá và Dynamic Island.
  Dynamic Island chỉ có trên iPhone hỗ trợ; máy khác vẫn có màn hình khoá.
- Đồng hồ hệ thống `Text(timerInterval:)` tự vẽ số giây. HealthKit quản lý phiên
  tập đang chạy; app kiểm tra mốc thời gian mỗi 0,2 giây và chỉ gửi cập nhật
  ActivityKit khi đổi pha hoặc người dùng điều khiển. Không phát âm thanh câm.
- Tiếng tích kêu ở mốc 3, 2, 1 giây cuối của mọi pha, có thanh âm lượng riêng
  trước hoặc trong buổi tập; kéo về 0 để im lặng. Audio session dùng `playback + mixWithOthers`: vẫn nghe được
  khi khoá màn hình/Silent và không dừng nhạc YouTube, Apple Music đang phát.
- Chỉ yêu cầu quyền **ghi Buổi tập**, không đọc nhịp tim/lịch sử sức khoẻ. Tắt
  thu thập dữ liệu cảm biến của workout data source. Buổi tập được lưu dưới loại
  tập thể lực (`functionalStrengthTraining`) khi hoàn thành hoặc bấm kết thúc.
- Nếu từ chối quyền, không bắt đầu phiên; app hiển thị lý do. Bản mới cần iOS 26+.
- Lưu phiên native bằng Codable/UserDefaults và mốc Date; mở lại app khôi phục
  đúng pha và thời gian, kể cả khi không có tick nào trong thời gian ở nền.
- Chạm Live Activity để mở app điều khiển. Các nút điều khiển hiện nằm trong app.

Tuỳ chọn tiếng tích native được lưu riêng; cài đặt PWA không tự chuyển sang app native.

## Giới hạn hệ thống cần biết

Khoá màn hình bằng nút sườn không phải tắt nguồn. Tắt hẳn hoặc khởi động lại điện
thoại không duy trì Live Activity. Khi vào lại app, phiên lưu sẽ tính lại theo giờ.

Live Activity có dữ liệu pha cùng mốc bắt đầu/kết thúc. Khi hệ thống đánh dấu
quá hạn mà chưa nhận được pha mới, giao diện hiện “Mở app để cập nhật” và không
hiện lại số rep/hiệp cũ như thể đang chạy. `staleDate` là dấu hiệu dữ liệu quá hạn,
không phải lời hứa iOS sẽ render đúng thời điểm đó.

Nếu phiên HealthKit bị gián đoạn, app báo lỗi và tạm dừng. Khi mở lại, app thử
khôi phục phiên HealthKit; nếu không còn phiên nền thì yêu cầu bấm Tiếp tục.
Không cam kết chạy tiếp khi người dùng force quit, tắt nguồn hoặc hệ thống chấm
dứt phiên. Khi không còn được thực thi, app không thể tự gửi cập nhật ActivityKit.

Người dùng/iOS có thể loại bỏ Live Activity; giới hạn hoạt động là 8 giờ. Không
dùng BackgroundTasks để giả định được đánh thức đúng ranh giới hiệp. Hành vi
HealthKit và chuyển pha khi khoá máy phải được xác nhận trên iPhone thực tế.

Tài liệu Apple:
- https://developer.apple.com/documentation/activitykit/displaying-live-data-with-live-activities
- https://developer.apple.com/documentation/widgetkit/displaying-dynamic-dates
- https://developer.apple.com/videos/play/wwdc2025/322/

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
`com.doquan.bamgio.native.activity`; đổi đồng bộ nếu Team yêu cầu. Team cá nhân đã được chọn cho app trên máy này; khi build CLI đặt cùng
`DEVELOPMENT_TEAM` cho cả hai target. Chưa có chứng chỉ phát hành, App Store icon
hoặc phân phối TestFlight/App Store.

## Checklist máy thật trước khi phát hành

1. Cho phép ghi Buổi tập, bắt đầu với 2 rep × 2 hiệp, tập 10s/nghỉ hiệp 5s/
   nghỉ rep 10s. Rút cáp hoặc chạy không debugger; khoá màn hình trên 2 phút.
   Kiểm tra chuyển Tập → Nghỉ → Hiệp 2 → Nghỉ rep → Rep 2, đồng hồ pha reset
   đúng lúc và thanh tiến độ tăng. Lặp với hiệp dài để vượt thời gian nền ngắn.
2. Phát nhạc bằng YouTube/Apple Music rồi chạy các pha 5 giây: xác nhận nhạc không
   dừng, tiếng tích kêu đúng 3-2-1 khi app mở và khi khoá màn hình. Tắt công tắc
   giữa buổi về 0 và xác nhận các pha sau không còn tiếng tích.
3. Về Home, mở app khác: kiểm tra Island compact, nhấn giữ expanded, chạm mở app.
4. Tạm dừng: đếm ngược đứng yên trên cả hai bề mặt. Tiếp tục/bỏ qua pha: mốc kết
   thúc cập nhật. Kết thúc: Live Activity biến mất.
5. Để buổi ngắn hết ở nền: kiểm tra Activity được dọn và buổi tập được lưu.
   Nếu mất cập nhật, ghi lại nhãn cuối cùng/thời điểm rồi mở app xem báo lỗi.
6. Tắt quyền Live Activity: app báo rõ nhưng bộ đếm vẫn chạy.
7. Force quit/mở lại, màn hình Always On, tiết kiệm pin và font lớn: kiểm tra trên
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

## Bản cập nhật rep/hiệp

- Đã build/ký HealthKit thành công và cài, mở trên iPhone 17 của người dùng.
- Test Swift bổ sung kiểm tra ranh giới hiệp/nghỉ/rep, deadline không đổi giữa
  các tick, pause/resume/skip và kích thước payload pha.
- Ngày 25/09/2026, người dùng xác nhận thử thành công bản rep/hiệp trên iPhone
  thật sau khi được hướng dẫn kiểm tra chuyển pha khi khoá màn hình và Dynamic
  Island. Đây là xác nhận thủ công của người dùng, không phải test tự động.
- Chưa kiểm chứng đầy đủ các tình huống force quit, khởi động lại, thu hồi quyền
  hoặc chạy nền kéo dài nhiều giờ; giữ checklist máy thật ở trên cho các lần sau.

## Bản cập nhật tiếng tích 3 giây cuối

- Ngày 26/09/2026, bản Debug đã được build/ký, cài và mở thành công trên iPhone
  17 của người dùng. Người dùng xác nhận tiếng tích hoạt động sau khi thử trên
  máy thật; tính năng hỗ trợ mọi pha và trộn với nhạc app khác.
- Vẫn giữ kiểm tra máy thật trong checklist cho các tình huống khoá màn hình lâu,
  force quit, thu hồi quyền hoặc thay đổi route âm thanh Bluetooth/AirPlay.
- Khi app ở nền hoặc màn hình khoá, một `AVAudioEngine` phát audio timeline đã
  lên lịch trước cho toàn buổi. Session dùng `playback + mixWithOthers` và app
  khai báo background audio, nên không phụ thuộc Timer/notification volume và
  vẫn trộn với nhạc app khác. Một buffer im lặng nhỏ giữ timeline sống giữa pha.
- Khôi phục phiên HealthKit kiểm tra trạng thái trước khi gọi pause/resume; không
  gọi `resume()` lặp trên một phiên đã `Running`, vì lỗi đó sẽ tạm dừng buổi tập
  và huỷ các âm thanh nền đã lên lịch.
