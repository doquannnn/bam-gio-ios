# Bấm Giờ — iOS native

SwiftUI app + WidgetKit/ActivityKit extension, iPhone iOS 26 trở lên. Không dùng
dependency ngoài. Mở `BamGio.xcodeproj`, chọn scheme **BamGio**.

Mã nguồn PWA được theo dõi tại [doquannnn/bam-gio-tap-luyen](https://github.com/doquannnn/bam-gio-tap-luyen). Quy trình ghi nhánh và commit PWA nguồn cho từng lần chuyển tính năng nằm trong [docs/pwa-parity.md](docs/pwa-parity.md).

## Phạm vi hiện tại

- Giao diện cài đặt, bộ đếm, timeline và hoàn thành theo design system chuyển từ PWA
  (token trong `Shared/BamDesign.swift`, component trong `BamGio/DesignSystem/`,
  quy tắc trong [docs/ios-ui-foundation.md](docs/ios-ui-foundation.md));
  các điều khiển dùng SwiftUI native. Cài đặt tiếng tích và Sức khỏe là phần riêng
  của iOS; giữ màn hình/âm thanh nền tiếp tục do phiên HealthKit và audio session
  native quản lý.
- Cấu trúc và cài đặt giống PWA: chuẩn bị → rep → hiệp → nghỉ.
- Bắt đầu, tạm dừng, tiếp tục, bỏ qua pha và kết thúc.
- Live Activity hiển thị **rep/hiệp**, **thời gian còn lại từng pha** và thanh
  tiến độ toàn buổi trên màn hình khoá và Dynamic Island.
  Dynamic Island chỉ có trên iPhone hỗ trợ; máy khác vẫn có màn hình khoá.
- Đồng hồ hệ thống `Text(timerInterval:)` tự vẽ số giây. HealthKit quản lý phiên
  tập đang chạy; app kiểm tra mốc thời gian mỗi 0,2 giây và chỉ gửi cập nhật
  ActivityKit khi đổi pha hoặc người dùng điều khiển. Trong buổi tập một vòng
  lặp im lặng (mixWithOthers) giữ app chạy nền để gửi pha mới, kể cả khi tắt tiếng tích.
- Giao diện tiếng Anh. Công tắc **Keep screen on** giữ màn hình sáng khi đang tập
  và app đang mở; ở Home/app khác iOS vẫn khoá theo Khoá tự động.
- Tiếng tích kêu ở mốc 3, 2, 1 giây cuối của mọi pha, có thanh âm lượng riêng
  trước hoặc trong buổi tập; kéo về 0 để im lặng. Audio session dùng `playback + mixWithOthers`: vẫn nghe được
  khi khoá màn hình/Silent và không dừng nhạc YouTube, Apple Music đang phát.
- Chỉ yêu cầu quyền **ghi Buổi tập**, không đọc nhịp tim/lịch sử sức khoẻ. Tắt
  thu thập dữ liệu cảm biến của workout data source. Buổi tập được lưu dưới loại
  tập thể lực (`functionalStrengthTraining`) khi hoàn thành hoặc bấm kết thúc.
  Bấm **End** giữa buổi thì hộp xác nhận cho chọn lưu vào Sức khỏe hoặc kết thúc không lưu.
  Công tắc **Save to Health** (mặc định bật) tắt việc lưu: phiên HealthKit vẫn chạy
  (vẫn cần quyền ghi Buổi tập) để giữ app chạy nền khi khoá máy, nhưng kết thúc bằng
  huỷ nên không ghi gì vào Sức khỏe; hộp xác nhận chỉ còn nút "End Workout". Công tắc chỉ nằm ở màn Cài đặt (không mở được khi đang tập), nên chỉ
  đổi được trước khi bắt đầu buổi tập.
- Nếu từ chối quyền, không bắt đầu phiên; app hiển thị lý do. Bản mới cần iOS 26+.
- Lưu phiên native bằng Codable/UserDefaults và mốc Date; mở lại app khôi phục
  đúng pha và thời gian, kể cả khi không có tick nào trong thời gian ở nền.
- Chạm Live Activity để mở app điều khiển. Các nút điều khiển hiện nằm trong app.
- Siri/Phím tắt (`BamGio/StartWorkoutIntent.swift`): "Start intervals in Bam Gio" /
  "Bắt đầu hiệp tập với Bấm Giờ" hỏi mô tả buổi tập (thiếu số nào hỏi tiếp số đó) ngay trong Siri, rồi mở app và bắt đầu; Siri AI
  và app Phím tắt điền thẳng từng tham số. Câu nói gọi **hiệp/set là vòng ngoài**, rep là
  đoạn tập (ngược tên trong `WorkoutConfig`); đọc câu và đổi tên nằm trong
  `Shared/SpokenWorkout.swift`, có test. Phần không nói giữ cấu hình đã lưu; Siri đọc lại
  cấu hình thực tế trước khi chạy. Đang có buổi tập thì không ghi đè. Câu gọi tránh
  "workout"/"buổi tập"/"timer": Siri chuyển các câu đó cho Fitness/Đồng hồ của hệ thống.
  Siri tiếng Anh gọi app là "Bam Gio" (`CFBundleSpokenName`, `INAlternativeAppNames`).
- **Giới hạn Siri đã biết (thử trên iPhone 15/12/2026, Siri tiếng Anh):**
  - Câu gọi App Shortcut ("Start intervals in Bam Gio"…) chưa dùng được: Siri tiếng
    Anh không nhận ra tên "Bấm Giờ" nên chuyển câu sang Clock/Fitness. Cách đang dùng:
    tạo phím tắt riêng trong app Phím tắt (+ → tìm "Bấm Giờ" → Start Intervals) rồi gọi
    "Hey Siri, Start Intervals" theo tên phím tắt.
  - Sau khi đọc câu mô tả, Siri thường vẫn hỏi lại từng tham số (số hiệp, số rep, số
    giây): nhận dạng giọng nói làm sai/thiếu số trong câu dài nên `SpokenWorkout` không
    đọc đủ. Gõ cùng câu đó trong app Phím tắt thì chạy thẳng không hỏi lại. Cần xem log
    "Siri workout reply" (Console.app, bật Include Info Messages) để biết Siri nghe ra
    chữ gì trước khi chỉnh bộ đọc câu.
  - Bản tiếng Việt của câu gọi và Siri AI điền tham số trực tiếp chưa thử.

Tuỳ chọn tiếng tích native được lưu riêng; cài đặt PWA không tự chuyển sang app native.

## Giới hạn hệ thống cần biết

Khoá màn hình bằng nút sườn không phải tắt nguồn. Tắt hẳn hoặc khởi động lại điện
thoại không duy trì Live Activity. Khi vào lại app, phiên lưu sẽ tính lại theo giờ.

Live Activity có dữ liệu pha cùng mốc bắt đầu/kết thúc. Khi hệ thống đánh dấu
quá hạn mà chưa nhận được pha mới, giao diện hiện “Mở app để cập nhật” và không
hiện lại số rep/hiệp cũ như thể đang chạy. `staleDate` là dấu hiệu dữ liệu quá hạn,
không phải lời hứa iOS sẽ render đúng thời điểm đó.

Nếu phiên HealthKit bị gián đoạn, app báo lỗi và tạm dừng. Khi mở lại, app thử
khôi phục phiên HealthKit; nếu không còn phiên nền thì yêu cầu bấm Tiếp tục. Buổi tập
hết giờ trong lúc app không chạy được lưu/huỷ theo Save to Health, kết thúc đúng lúc hết giờ.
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
xcodebuild -project BamGio.xcodeproj -scheme BamGio \
  -destination 'generic/platform=iOS' -derivedDataPath /tmp/bamgio-native-build \
  CODE_SIGNING_ALLOWED=NO build
xcrun swiftc -module-cache-path /tmp/bamgio-swift-cache \
  Shared/Workout.swift Shared/SpokenWorkout.swift Tests/main.swift -o /tmp/bamgio-native-tests
/tmp/bamgio-native-tests
```

Pipeline local (verify → bản thử → người dùng duyệt → bản chính): xem
[docs/ci-local.md](docs/ci-local.md).

### UI test trên iPhone thật (BamGioUITests)

iPhone mở khoá, kết nối với Mac, không chạm máy trong lúc chạy (~7 phút):

```sh
xcodebuild test -project BamGio.xcodeproj -scheme BamGio \
  -destination 'id=<UDID iPhone>' -derivedDataPath /tmp/bamgio-uitest-device \
  -allowProvisioningUpdates DEVELOPMENT_TEAM=8C9R47832Y
```

App mở với `-uiTesting -uiTestReset` (chỉ bản Debug): dùng kho UserDefaults riêng của
test (`com.doquan.bamgio.native.uiTesting`, không đụng cài đặt/phiên thật) và xoá kho đó,
không nhận phiên HealthKit đang chạy của buổi tập thật, **không ghi buổi tập vào Sức khỏe**
(nút xác nhận luôn là "End Workout"), và hiện phần tử trợ năng ẩn `debug.idleTimer`,
`debug.bgPublishes` (số lần cập nhật Live Activity khi ở nền), `debug.audioRestarts`.
Các test: gõ số rồi bấm Start ngay; Keep screen on theo trạng thái buổi tập; công tắc
Save to Health giữ lựa chọn sau khi mở lại; ~3 phút
ở Home khi tắt tiếng tích; gián đoạn bằng Siri. Không test được khoá máy bằng nút
sườn và cuộc gọi đến.

Không dùng iOS Simulator: máy phát triển không đủ cấu hình nên đã gỡ thiết bị ảo
và runtime simulator. Mọi lần chạy thử giao diện và hành vi đều cài lên iPhone thật.

Chạy máy thật: chọn Apple Development Team cho **cả hai target**, chọn iPhone rồi
Run. Bundle ID đang dùng `com.doquan.bamgio.native` và
`com.doquan.bamgio.native.activity`; đổi đồng bộ nếu Team yêu cầu. Team cá nhân đã được chọn cho app trên máy này; khi build CLI đặt cùng
`DEVELOPMENT_TEAM` cho cả hai target. Chưa có chứng chỉ phát hành, App Store icon
hoặc phân phối TestFlight/App Store.

## Gia hạn chữ ký và chẩn đoán lỗi mở app

Bản cài qua Personal Team miễn phí có provisioning profile hạn 7 ngày.
Profile mới còn hạn trong Xcode trên Mac không chứng minh bản đang cài trên
iPhone còn hạn: cần build/ký và cài lại để đưa profile mới vào app trên máy.
Trust/Verify nhà phát triển là điều kiện riêng; không mặc định mọi lần gia hạn
đều cần bấm Trust hoặc đều đổi chứng chỉ ký.

### Tự gia hạn qua Wi-Fi

LaunchAgent `com.doquan.bamgio.renew` chạy `scripts/renew-device-signing.sh`
mỗi 15 phút và khi đăng nhập/khởi động Mac. Ngoài cửa sổ gia hạn script chỉ đọc
hạn đã lưu rồi thoát; chạy dày để bắt được lúc iPhone kết nối được. Khi bản đang
cài còn dưới 3 ngày, script:

0. Chỉ chạy khi Mac đang được dùng: màn hình khoá (hoặc chưa ai đăng nhập) thì bỏ
   qua, không tính lần thử, kiểm tra lại cả ngay trước `xcodebuild`. Lý do: khi
   màn hình khoá, keychain bị khoá (`-25308`), Xcode đọc không được thông tin
   Apple ID, coi như mất đăng nhập và tự xoá tài khoản khỏi Settings > Accounts.
1. Kiểm tra iPhone kết nối được với Mac (`devicectl` báo `available` hoặc
   `connected`) và Xcode còn tài khoản Apple ID; nếu không, thử lại lần sau.
2. Lấy nhánh `main` trên GitHub vào bản clone riêng ở `~/Library/Caches/BamGio`
   (tiến trình nền không được đọc `~/Desktop`) — **chỉ code đã push mới được cài**.
3. Chuyển profile cũ sang `~/Library/Caches/BamGio/profile-backup` để buộc Xcode
   tạo profile 7 ngày mới, build/ký cho `generic/platform=iOS` (không cần iPhone
   mở khoá), kiểm tra hạn mới, rồi cài đè qua Wi-Fi (thử 5 lần, cách 60 giây).

Giới hạn thử: mỗi kỳ gia hạn chỉ ký tối đa 2 lần (lượt 15 phút sau là lần 2); Xcode
mất đăng nhập Apple ID thì dừng ngay sau lần đầu. iPhone không kết nối được thì
không tính là một lần (chưa ký gì). Bộ đếm ở
`~/Library/Application Support/BamGio/renew-attempts`; khi đã dừng, agent không tự
thử lại nữa — xử lý xong chạy lệnh `FORCE=1` bên dưới (đặt lại bộ đếm). Kết quả
cuối (thành công hoặc dừng thử) được báo bằng thông báo macOS và gửi qua iMessage tới địa chỉ ghi ở dòng đầu của
`~/Library/Application Support/BamGio/imessage-to` (file nằm ngoài repo; không có
file thì bỏ qua). Lần đầu macOS có thể hỏi quyền cho agent điều khiển app Tin
nhắn. Tắt bằng `REPORT_IMESSAGE=0`.

Kết nối Wi-Fi cần Mac mở được TCP tới iPhone (dịch vụ `_remotepairing._tcp`,
thường cổng 49152). Mac thấy iPhone qua Bonjour nhưng `devicectl` vẫn báo
`unavailable` (lỗi 4016) thì kiểm tra VPN trên iPhone, mạng khách và cách ly thiết
bị (AP isolation) trên router; xem `log show --predicate 'process == "remotepairingd"'`.

Cài hoặc cập nhật agent sau khi sửa script: `scripts/install-renew-agent.sh`.
Log ở `~/Library/Logs/BamGio/renew.log`, hạn bản đang cài ở
`~/Library/Application Support/BamGio/installed-expiry`. Chạy ngay:
`FORCE=1 "$HOME/Library/Application Support/BamGio/renew-device-signing.sh"`.
Gỡ: `launchctl bootout gui/$(id -u)/com.doquan.bamgio.renew` và xoá plist trong
`~/Library/LaunchAgents`.

Điều kiện: Mac bật, đã đăng nhập, không ngủ suốt cửa sổ 3 ngày; iPhone cùng mạng
Wi-Fi. Không thể chạy trên cloud vì cần tài khoản Apple trong Xcode, keychain ký
và mạng nội bộ tới iPhone. Thông báo macOS hiện khi đã gia hạn xong, khi còn
dưới 24 giờ mà vẫn lỗi, và ngay lập tức khi Xcode mất đăng nhập Apple ID (lỗi
“No Accounts”/credentials keychain): đăng nhập lại ở Xcode > Settings > Accounts
rồi chạy lệnh `FORCE=1` ở trên.

Khi gặp “Is No Longer Available”, **ghi nhận bằng chứng trước khi cài đè**:

1. Ghi thông báo chính xác, ngày cài bản hiện tại và hạn profile của bản trên
   iPhone nếu lấy được. Nếu không lấy được, ghi rõ chưa xác minh; không lấy hạn
   profile trên Mac thay cho hạn của bản trên iPhone.
2. Kiểm tra Cài đặt → Cài đặt chung → VPN & Quản lý thiết bị → Developer App:
   ghi trạng thái tin cậy/xác minh, nút Trust/Verify nếu có và lỗi khi bấm.
3. Kiểm tra profile của cả app và Activity extension, chứng chỉ ký và liệu
   chứng chỉ có thay đổi. Ghi chính xác thao tác nào làm app mở được.
4. Khi được yêu cầu gia hạn/cài lại, build và cài đè để giữ dữ liệu. Nếu iPhone
   yêu cầu Trust/Verify, thực hiện trên máy có Internet rồi thử mở lại.

### Sự cố ngày 02/10/2026

- iPhone báo “Bấm Giờ Is No Longer Available”, trong khi Xcode đã có profile
  mới tạo ngày 02/10. Chưa lấy được profile của bản cũ trước khi cài đè.
- Build/ký và cài đè app cùng extension lên iPhone 17 thành công. Profile nhúng
  trong bản mới hết hạn ngày 09/10/2026 lúc 19:53 (giờ Việt Nam).
- Kiểm tra `codesign` ngoài sandbox xác nhận chữ ký hợp lệ. Tuy nhiên, launch
  vẫn bị iPhone chặn với lỗi Security liệt kê các khả năng: chữ ký không hợp lệ,
  thiếu entitlement hoặc profile chưa được người dùng tin cậy. Lỗi này không
  tự xác định duy nhất nguyên nhân là Trust.
- Sau khi được hướng dẫn kiểm tra Trust/Verify, người dùng xác nhận mở được
  app, nhưng chưa nói rõ thao tác nào đã gỡ chặn.
- Vì vậy, chưa kết luận được lỗi ban đầu là hết hạn hay mất xác minh/tin cậy.
  Chuỗi “bản cũ hết hạn → cài bản gia hạn → cần Trust/Verify” là giả thuyết,
  không phải nguyên nhân đã được chứng minh.
- `devicectl` trong sandbox từng timeout; chạy với quyền được cho phép thấy
  máy ngay. `codesign` trong sandbox cũng báo lỗi trust/entitlement gây hiểu
  nhầm, nhưng kiểm tra ngoài sandbox đạt. Không kết luận chữ ký hỏng chỉ từ
  lỗi trong sandbox.

Nguồn Apple về hạn Personal Team:
https://developer.apple.com/help/account/basics/about-your-developer-account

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
   Xem thêm log ở Console.app (mục "Chẩn đoán Dynamic Island đứng" bên dưới).
6. Tắt quyền Live Activity: app báo rõ nhưng bộ đếm vẫn chạy.
7. Đang tập ở nền thì gây gián đoạn âm thanh: gọi điện/FaceTime, gọi Siri, mở
   video/ghi âm ở app khác rồi quay về Home. Xác nhận tiếng tích kêu lại và Island
   vẫn sang pha mới mà không cần mở app.
8. Force quit/mở lại, màn hình Always On, tiết kiệm pin và font lớn: kiểm tra trên
   thiết bị thật.

Repo iOS này độc lập với Netlify; push tại đây không deploy PWA.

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

## Chẩn đoán Dynamic Island đứng

- Ngày 08/10/2026, người dùng báo Dynamic Island đôi khi giữ pha cũ khá lâu rồi
  mới nhảy (hay gặp sau khi mở app khác), lúc đó có khi cũng mất tiếng tích; tiếng
  tích đang bật, không đeo tai nghe.
- Live Activity chỉ tự chạy số giây; sang pha mới cần app còn chạy nền để gửi cập
  nhật. Trước bản sửa, `CountdownAudio` không xử lý gián đoạn audio session, đổi
  cấu hình phần cứng hay media services reset: iOS dừng engine và app không bật
  lại cho tới lần đồng bộ sau, nên mất cả tiếng tích lẫn một nguồn giữ app chạy nền.
- Bản sửa: nghe `interruptionNotification` (iOS 26) hoặc
  `resumptionRecommendationNotification` (iOS 27+, API cũ bị deprecate từ 27),
  `AVAudioEngineConfigurationChange` và `mediaServicesWereResetNotification`
  (dựng lại engine), rồi đồng bộ lại cả âm thanh và Live Activity theo thời gian
  hiện tại. Đổi pha chỉ lên lịch lại, không còn tắt rồi bật lại audio session.
- Review lần 2: lên lịch thất bại trong lúc bị ngắt (cuộc gọi dài qua ranh giới
  pha) không còn xoá ý định phát, nên hết gián đoạn vẫn phát lại; lần đồng bộ bị
  bỏ qua vì app đang bận được Timer chạy lại ngay; thông báo audio không còn chặn
  queue nội bộ của hệ thống chờ main thread. `staleDate` lùi 2 giây sau cuối pha
  để Island không nháy “Mở app để cập nhật” ở mỗi ranh giới.
- Log (mức notice, còn lưu lại sau đó): Console.app trên Mac → chọn iPhone → lọc subsystem
  `com.doquan.bamgio.native` (category `audio`, `activity`, `health`, `app`). Mỗi
  lần gửi Live Activity ghi `Publish R1 H4 … bg=true/false`; khoảng trống giữa
  các dòng Publish cho biết app không được chạy trong khoảng đó.
- Đã build Simulator và test logic Swift đạt. **Chưa xác nhận trên iPhone thật**
  rằng lỗi hết; chưa rõ nguyên nhân duy nhất vì chưa có log của lần bị đứng.
  Chưa tìm được tài liệu Apple xác nhận iPhone cần thêm background mode riêng cho
  `HKWorkoutSession`, nên bản này không đổi `UIBackgroundModes`.

## Bản sửa Island đứng, giữ sáng màn hình, tiếng Anh (21/10/2026)

Nhánh `fix/island-autolock-english`.

- **Island không chạy tiếp sau khi thoát app:** trước đây mỗi lần đổi pha
  `CountdownAudio` dừng rồi `start()` lại engine; khi app đã ở nền, lần start có
  thể thất bại, app tắt audio session và bị iOS treo tới khi mở lại (khớp triệu
  chứng "vào app rồi ẩn app thì chạy lại"). Khi âm lượng tích = 0 app còn không
  phát audio nào. Bản sửa: engine + vòng lặp im lặng chạy liên tục cả buổi, đổi
  pha chỉ thay hàng đợi tiếng tích; lỗi thì thử lại mỗi 3 giây; khi scene ra nền
  app kiểm tra audio và đồng bộ Live Activity trong một background task.
- Nếu app vẫn bị treo, Island/màn hình khoá đếm **tổng thời gian còn lại** (mốc kết
  thúc buổi vẫn đúng) kèm "Open app to update" thay cho "—:—" đứng yên.
- Khôi phục được chạy từ `AppDelegate` lúc launch, nên khi iOS mở lại app ở nền
  sau crash để khôi phục phiên HealthKit, store vẫn khôi phục mà không cần giao diện.
- **Giữ sáng màn hình:** `isIdleTimerDisabled` khi bật Keep screen on, buổi tập
  đang chạy (không tạm dừng) và app đang mở. iOS không cho app ở nền chặn khoá máy.
- **iOS 27:** Island compact ẩn chữ "R1 S2" khi `isDynamicIslandLimitedInWidth`
  (Island lúc xoay ngang); thêm bố cục `.small` cho Smart Stack Apple Watch/CarPlay.
- Rà soát: ô số đang gõ dở rồi bấm Start không còn bị bỏ qua (ghi ngay giá trị hợp
  lệ); tiếng tích không còn trễ 0,1 giây; thông báo lỗi audio nêu rõ hậu quả.
- Đã build app + extension cho iPhone và test logic Swift đạt. **Chưa xác nhận
  trên iPhone thật** các tình huống Island/khoá máy; xem checklist ở trên.
- 21/10/2026, kiểm tra trên iPhone 17 thật:
  - Qua iPhone Mirroring: Island tự chuyển pha khi về Home, khi tắt tiếng tích và khi
    mở app Files; tạm dừng/bỏ qua/kết thúc đúng.
  - BamGioUITests: gõ số rồi Start ngay — đạt; Keep screen on (đang chạy bật, tạm
    dừng/kết thúc/tắt công tắc tắt) — đạt; ~3 phút ở Home khi tắt tiếng tích — đạt
    (18 lần cập nhật Live Activity khi ở nền, Island qua đủ 18 pha, không lần nào
    "Open app to update"); gián đoạn bằng Siri — đạt (Siri trả lời, Island vẫn
    cập nhật ở nền qua các lần đổi pha sau đó, không bị đánh dấu quá hạn).
  - XCTest trên iOS 27 không nhận ra giao diện Siri mới: `siriService.activate` chờ
    60 giây rồi báo "Timed out waiting for Siri to activate" và cắt ngang thân test,
    kể cả khi gọi trên luồng khác. Test gọi Siri trên luồng nền, coi đúng lỗi đó là
    lỗi đã biết và làm xong mọi kiểm tra trong ~45 giây sau khi gọi Siri.
  - Chưa kiểm tra: khoá máy bằng nút sườn, cuộc gọi đến, màn hình thật sự không tắt.
