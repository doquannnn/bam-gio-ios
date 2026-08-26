# App native (iOS)

Bản viết lại bằng SwiftUI. **PWA trong `src/` và `public/` không đụng tới** — nó
vẫn chạy trên Netlify như cũ và là đường lui khi profile ký có vấn đề.

## Tình trạng

| Phần | Trạng thái |
|---|---|
| `BamGioCore` — logic thuần (đếm giờ, dựng lịch, định dạng) | ✅ xong, đã đối chiếu với bản JS |
| Mốc `Date` cho Live Activity | ✅ xong |
| Xcode project + màn hình đếm giờ | ✅ chạy trên simulator |
| Âm thanh (`AVAudioSession` + bíp tự sinh) | ✅ session đã kiểm, **chưa nghe thử** |
| UI test bấm nút thật | ✅ 6 bài |
| Giữ màn hình sáng (`isIdleTimerDisabled`) | ✅ một dòng |
| Màn hình cài đặt + lưu cài đặt | ⏳ chưa làm |
| Widget Live Activity (`ActivityAttributes`) | ⏳ chưa làm |

⚠️ Mới kiểm được trạng thái **sẵn sàng**. Chưa bấm thử nút nào, nên phần đang
chạy (vòng tròn vơi dần, đổi màu sang xanh khi vào pha tập, màn hình hoàn thành)
vẫn chưa ai nhìn thấy.

Muốn điều khiển app từ Claude Code thì `xcode-select` toàn hệ thống phải trỏ vào
Xcode thật — biến `DEVELOPER_DIR` không đủ, vì công cụ điều khiển đọc thiết lập
toàn hệ thống:

```bash
sudo xcode-select -s /Users/doquan/Downloads/Xcode-beta.app/Contents/Developer
```

## BamGioCore

Cổng sang từ `src/js/engine.js`, `schedule.js`, `format.js`. Không phụ thuộc
UIKit/SwiftUI nên `swift build` chạy được trên máy chỉ có Command Line Tools.

```bash
cd ios/BamGioCore && swift build
```

Giữ nguyên những ràng buộc gốc:

- **Không cộng dồn từng tick.** `Engine` giữ `baseMs` + `startTs` rồi tính lại
  elapsed mỗi lần `sync()`. Màn hình tắt hay app xuống nền, quay lại vẫn đúng giờ.
- Đồng hồ tiêm qua `Engine(now:)` để test tua thời gian.
- Mọi mốc thời gian là **mili giây**; quy đổi từ giây xảy ra đúng một lần trong
  `Schedule.build`.
- `Config` kẹp biên ngay trong bộ khởi tạo — bên JS việc này nằm ở
  `sanitizeConfig`, ở đây kiểu dữ liệu gánh luôn nên không quên gọi được.

## Việc tiếp theo — bắt đầu từ đây

Làm **Live Activity** (widget khoá màn hình + Dynamic Island). Mọi điều kiện cần
đã xong: mốc `Date` có và đã test, audio session đã chốt, `UIBackgroundModes`
đã bật.

Các bước:

1. Thêm target Widget Extension vào `BamGio.xcodeproj`. Project viết tay —
   xem cách target `BamGioUITests` được thêm ở commit "Thêm UI test bấm nút
   thật", làm tương tự (`com.apple.product-type.app-extension` + WidgetKit).
2. `ActivityAttributes` với ContentState mang: `phaseInterval`, `pauseDate`,
   nhãn pha, màu, chuỗi Rep/Hiệp.
3. Widget dùng `Text(timerInterval:pauseTime:countsDown:)` — **đừng** cập nhật
   mỗi giây, đọc mục "Mốc Date" bên dưới trước khi viết.
4. `WorkoutModel` gọi `Activity.request` lúc bắt đầu, `Activity.update` ở sự
   kiện `.phase`, `Activity.end` lúc xong hoặc đặt lại.

Sau đó mới tới màn hình cài đặt: hiện `Config` vẫn đang cứng ở mặc định
(3 rep × 4 hiệp × 30s), chưa có chỗ sửa và chưa lưu xuống đĩa.

Còn nợ chưa kiểm: **chưa ai nghe thử tiếng bíp**. Mở app trên simulator bấm
"Bắt đầu" là biết, nhớ mở volume máy Mac.

## Chạy app

```bash
cd ios
xcodebuild -project BamGio.xcodeproj -scheme BamGio \
  -destination 'platform=iOS Simulator,name=iPhone 17' build
```

Project viết tay, không dùng XcodeGen hay Tuist — giữ đúng nguyên tắc không kéo
dependency build về. Thư mục `BamGio/` là `PBXFileSystemSynchronizedRootGroup`,
tức là **thêm file .swift vào đó là Xcode tự nhận**, không phải sửa
`project.pbxproj`.

`BamGioCore` gắn vào bằng `XCLocalSwiftPackageReference` — một bản duy nhất,
app và `swift test` dùng chung.

⚠️ Lần cài đầu tiên sau khi tải runtime mới có thể mất **hơn 2 phút** — simulator
đang dựng cache lần đầu, không phải treo. Đừng ngắt giữa chừng: `simctl` bị
`SIGTERM` sẽ để lại khoá, và mọi lệnh sau đó đứng hình. Lỡ dính thì:

```bash
pkill -9 -f simctl
killall -9 com.apple.CoreSimulator.CoreSimulatorService
```

Nếu Xcode không nằm ở `/Applications` (ví dụ `Xcode-beta.app` trong
`~/Downloads`), trỏ bằng biến môi trường, khỏi cần `sudo xcode-select`:

```bash
DEVELOPER_DIR=~/Downloads/Xcode-beta.app/Contents/Developer xcodebuild …
```

## Kiến trúc phía app

- `BamGioCore.Engine` — logic thuần, không biết gì về SwiftUI.
- `WorkoutModel` — `@Observable`, nối engine với SwiftUI, giữ nhịp vẽ 100ms
  bằng một `Task`. Nhịp này thuần tuý là chuyện VẼ: nó trôi hay bị bóp cũng
  không ảnh hưởng độ chính xác, vì `sync()` tính lại từ đồng hồ thực.
- `TimerScreen` — chỉ vẽ, không giữ state buổi tập, đúng như `views/` bên PWA.
- `PhaseTheme` — màu và nhãn tiếng Việt, cổng sang từ `src/js/theme.js`. Trong
  đó `describeRepSet` giữ nguyên luật "pha nghỉ đếm theo hiệp SẮP tới".

## UI test

```bash
cd ios
xcodebuild -project BamGio.xcodeproj -scheme BamGio \
  -destination 'platform=iOS Simulator,name=iPhone 17' test
```

`BamGioUITests` bấm nút thật trên simulator. Nó canh đúng phần mà biên dịch sạch
KHÔNG bao giờ bắt được: nút có bấm được không, nhãn có đổi không, tạm dừng thì số
có đứng lại không, bỏ qua hết lịch có ra màn hình hoàn thành không.

Cần vì hai lẽ: `swift test` chỉ chạm tới `BamGioCore`, còn công cụ điều khiển
simulator thì phụ thuộc môi trường (xem mục dưới). UI test chạy được ở mọi nơi có
Xcode.

Các phần tử có `accessibilityIdentifier`: `phaseLabel`, `bigNumber`, `repSet`,
`nextPhase`, `doneIcon`, `primaryButton`, `skipButton`, `resetButton`. Đổi tên
là test đỏ.

Test còn lưu ảnh màn hình vào `NSTemporaryDirectory()` của runner. Lấy ra:

```bash
find ~/Library/Developer/CoreSimulator/Devices/<UDID>/data/Containers/Data/Application \
  -name 'bamgio-*.png'
```

⚠️ Bỏ qua HẾT lịch mặc định tốn **24** lần bấm, không phải 23: 24 pha ⇒ 23 lần
nhảy để tới pha cuối, rồi 1 lần nữa mới kết thúc buổi tập.

## Panel điều khiển simulator từ Claude Code

Công cụ này đọc `xcode-select` **một lần lúc khởi động phiên** rồi nhớ luôn. Đổi
`xcode-select` giữa chừng thì nó vẫn tìm ở chỗ cũ, và báo lỗi không nạp được
`SimulatorKit.framework`. Cách xử: đặt `xcode-select` cho đúng TRƯỚC, rồi mới mở
phiên Claude Code.

Đừng chữa bằng symlink từ đường dẫn cũ sang chỗ mới: `attach` sẽ chạy, nhưng
`screenshot` crash liên tục vì framework của Apple nạp qua bundle symlink bị
chặn. Đã thử, phải gỡ.

## Âm thanh — đánh đổi của bản web đã biến mất

`src/js/audio.js` phải bắt người dùng chọn một trong hai, vì WebKit ánh xạ
`'transient'`/`'ambient'` về AmbientSound và `'playback'` về MediaPlayback:

- nghe nhạc app khác được, **nhưng** gạt Silent là mất tiếng bíp; hoặc
- bíp kêu cả khi gạt Silent, **nhưng** iOS cắt nhạc app khác.

`AVAudioSession` cho cả hai cùng lúc:

```swift
try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
```

Đã kiểm bằng log từ app đang chạy trên simulator:

```
audio session: category=AVAudioSessionCategoryPlayback mixWithOthers=true
```

Nên công tắc "Nghe nhạc app khác" ở đây chỉ còn là sở thích, không phải một sự
đánh đổi nữa.

`.playback` cộng với `UIBackgroundModes = audio` còn giữ tiến trình sống lúc
khoá máy — điều kiện cần để sau này gọi `Activity.update` khi chuyển pha.

⚠️ `INFOPLIST_KEY_UIBackgroundModes` **không phải build setting có thật** — đặt
nó thì Xcode bỏ qua im lặng. Phải dùng `BamGio-Info.plist` với `INFOPLIST_FILE`;
`GENERATE_INFOPLIST_FILE` vẫn bật và các khoá tự sinh vẫn được trộn vào.

⚠️ Kiểm Info.plist thì nhớ `-o -`: `plutil -extract KEY json FILE` **ghi đè
chính file đó**. Đúng thứ tự an toàn là
`plutil -extract UIBackgroundModes json -o - <file>`.

Tiếng bíp là sóng sin/vuông tự sinh bằng `AVAudioEngine`, giữ nguyên tần số và
tiết tấu của `audio.js` — không có file âm thanh nào phải đóng gói.

## Giữ màn hình sáng

```swift
UIApplication.shared.isIdleTimerDisabled = on
```

Một dòng, thay cho 355 dòng `wake.js` + `wake-video.js`: hai lớp chạy song song,
watchdog 4 giây, lưới tua ngược, và một file MP4 dài một tiếng.

## Mốc Date — đọc trước khi viết widget

`EngineSnapshot` có `phaseInterval`, `workoutInterval` và `pauseDate` để đưa
thẳng vào `Text(timerInterval:pauseTime:countsDown:)`.

**Đừng cập nhật Live Activity mỗi giây.** App bị treo khi khoá máy nên không gọi
được, và ActivityKit cũng bóp hạn mức cập nhật. `Text(timerInterval:)` tự đếm
trong tiến trình của hệ thống — app không cần đụng vào.

Mấy mốc này dựa trên `Engine.originMs`, tức `now() - elapsed`. Trong suốt một
lần chạy nó bằng `startTs - baseMs`, một hằng số, nên các Date **không nhảy**
giữa hai lần sync — kể cả sau khi app bị treo 200 giây rồi tỉnh lại. Nhờ vậy
ContentState chỉ đổi khi thật sự sang pha mới. Trục chỉ dịch ở đúng bốn chỗ:
`load`, `reset`, `start` (chạy tiếp sau tạm dừng) và `skip`.

⚠️ `Engine(now:)` **phải trả epoch mili giây**. Tiêm đồng hồ đơn điệu kiểu
uptime vào là mọi mốc Date sai hết.

Còn việc đổi nhãn pha ("Tập" → "Nghỉ giữa hiệp"), màu và số rep/hiệp thì
`Text(timerInterval:)` không lo được — phải gọi `Activity.update`. App đang bị
treo lúc khoá máy, nên cần background mode `audio` giữ tiến trình sống. App vốn
đã cần thứ đó để bíp lúc khoá máy, nên nó rơi ra miễn phí — nhưng phải chốt
thiết kế audio session TRƯỚC khi viết widget.

### Chạy test

```bash
cd ios/BamGioCore && swift test
```

⚠️ **Cần Xcode đầy đủ.** Command Line Tools không kèm `Testing.framework` lẫn
`XCTest.framework`, nên `swift test` sẽ đỏ với lỗi `Library not loaded` cho tới
khi cài Xcode. Biên dịch thì vẫn sạch (`swift build --build-tests`).

Nếu gặp lỗi `CodeSign … resource fork, Finder information, or similar detritus
not allowed`: thư mục repo nằm trong Desktop nên file build bị dính extended
attribute. Dựng ra ngoài là xong:

```bash
swift test --scratch-path /tmp/bamgio-build
```

Trong lúc chưa có Xcode, phần port đã được kiểm bằng cách khác: một kịch bản
801 dòng chạy song song trên cả Swift lẫn JS (9 cấu hình, 8 kịch bản engine,
toàn bộ sự kiện và snapshot) rồi diff — khớp từng ký tự. Phần mốc `Date` không
có bản JS để đối chiếu nên được kiểm bằng 26 bất biến riêng. Bộ test Swift
Testing trong `Tests/` là bản chính thức, sẽ chạy được ngay khi Xcode xong.
