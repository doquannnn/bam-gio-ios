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
| Live Activity — widget khoá màn hình | ✅ đã xem chạy thật trên simulator |
| Live Activity — Dynamic Island | ⚠️ viết xong, **simulator không hiện được** (xem dưới) |
| Icon app | ✅ lấy từ icon PWA |
| Chạy trên iPhone thật | ⏳ **chờ bạn đăng nhập Apple ID** — xem mục dưới |
| Màn hình cài đặt + lưu cài đặt | ⏳ chưa làm |

Muốn điều khiển app từ Claude Code thì `xcode-select` toàn hệ thống phải trỏ vào
Xcode thật — biến `DEVELOPER_DIR` không đủ, vì công cụ điều khiển đọc thiết lập
toàn hệ thống:

```bash
sudo xcode-select -s /Applications/Xcode-beta.app/Contents/Developer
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

**1. Đưa app lên iPhone thật.** Mọi thứ phía code đã xong; chỉ còn khâu ký, mà
khâu đó cần Apple ID của bạn. Xem mục "Cài lên iPhone thật" bên dưới. Cắm được
máy rồi thì có ba thứ chờ kiểm mà simulator không trả lời được: Dynamic Island,
tiếng bíp, và chuyện app có sống nổi suốt một buổi tập lúc khoá máy hay không.

**2. Màn hình cài đặt.** `Config` hiện vẫn cứng ở mặc định (3 rep × 4 hiệp ×
30s, nghỉ hiệp 15s, nghỉ rep 60s, chuẩn bị 10s), chưa có chỗ sửa và chưa lưu
xuống đĩa. Bên PWA việc này nằm ở `src/js/prefs.js` + `views/`, cứ cổng sang.

`Config` đã tự kẹp biên trong bộ khởi tạo và đã `Codable` (khoá thiếu thì lùi về
mặc định, không ném lỗi), nên phía lưu trữ chỉ còn là `UserDefaults` + `JSONEncoder`.
`WorkoutModel.config` có `didSet` nạp lại lịch, nên gắn vào là chạy.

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

## Cài lên iPhone thật

Đây là chỗ **bắt buộc phải có bạn** — ký code cần Apple ID, mà mật khẩu thì
Claude Code không nhập được. Kiểm nhanh xem máy đã có gì chưa:

```bash
security find-identity -v -p codesigning
```

Ra `0 valid identities found` nghĩa là chưa đăng nhập Apple ID vào Xcode.

### Làm một lần

1. **Xcode → Settings → Accounts → "+" → Apple ID**, đăng nhập. Tài khoản
   thường (miễn phí) là đủ, không cần trả 99 đô.
2. Mở `ios/BamGio.xcodeproj`. Chọn target **BamGio** → tab
   **Signing & Capabilities** → **Team** = tên bạn (Personal Team). Làm y hệt
   cho target **BamGioWidget** — thiếu bước này thì widget không ký được và cả
   app không cài được.
3. Trên iPhone: **Cài đặt → Quyền riêng tư & Bảo mật → Chế độ nhà phát triển**
   → bật → máy khởi động lại.
4. Cắm cáp, mở khoá iPhone, bấm **Tin cậy** máy Mac này.
5. Trong Xcode chọn iPhone của bạn ở thanh thiết bị rồi bấm ▶.
6. Lần chạy đầu iPhone sẽ chặn: **Cài đặt → Cài đặt chung → VPN & Quản lý thiết
   bị** → tin cậy chứng chỉ nhà phát triển.

Xong bước 2, dòng lệnh cũng chạy được (`DEVELOPMENT_TEAM` lấy từ Xcode):

```bash
xcodebuild -project BamGio.xcodeproj -scheme BamGio \
  -destination 'platform=iOS,name=<tên iPhone>' \
  -allowProvisioningUpdates DEVELOPMENT_TEAM=XXXXXXXXXX build
```

Thiếu `-allowProvisioningUpdates` là Xcode không tự tạo profile được.

⚠️ **Tài khoản miễn phí: profile hết hạn sau 7 ngày.** App vẫn nằm trên máy
nhưng mở lên là văng. Cắm lại vào Mac và chạy lại là xong. Muốn khỏi phiền thì
mới cần Apple Developer Program (99 đô/năm, profile 1 năm, và có TestFlight).

Bundle ID đang là `com.doquan.bamgio` và `com.doquan.bamgio.widget`. Đổi thì
phải đổi cả hai, và ID của widget **bắt buộc** có ID của app làm tiền tố.

### Đã chuẩn bị sẵn

- Biên dịch cho kiến trúc máy thật đã sạch:
  `xcodebuild -sdk iphoneos CODE_SIGNING_ALLOWED=NO build`.
- Icon app đã có (`BamGio/Assets.xcassets/AppIcon.appiconset`), lấy từ icon của
  bản PWA — xem `README.txt` trong đó. Trước đó app cài lên là một ô trắng trơn.
- Deployment target 17.0, chỉ iPhone (`TARGETED_DEVICE_FAMILY = 1`).
- Live Activity không cần entitlement gì thêm, nên tài khoản miễn phí vẫn chạy.

### Cắm được máy thật rồi thì kiểm ba thứ này

Đây là ba chỗ simulator không trả lời được:

1. **Dynamic Island** — simulator chặn hẳn (xem mục Live Activity).
2. **Tiếng bíp** — chưa ai nghe. Nhớ thử cả khi gạt công tắc Silent, và trong
   lúc đang nghe nhạc app khác.
3. **Khoá máy suốt một buổi tập dài.** Simulator giữ tiến trình sống thoải mái,
   iPhone thật thì khắt khe hơn. `AVAudioEngine` chạy liên tục từ lúc bấm "Bắt
   đầu" nên CoreAudio vẫn kéo buffer đều — về lý là đủ để giữ app sống. Nếu
   thực tế widget đứng hình giữa chừng thì đó chính là chỗ hỏng: app bị treo,
   `Activity.update` không gọi được nữa. Con số vẫn chạy (hệ thống tự đếm),
   nhưng nhãn pha thì kẹt lại.

## Kiến trúc phía app

- `BamGioCore.Engine` — logic thuần, không biết gì về SwiftUI.
- `WorkoutModel` — `@Observable`, nối engine với SwiftUI, giữ nhịp vẽ 100ms
  bằng một `Task`. Nhịp này thuần tuý là chuyện VẼ: nó trôi hay bị bóp cũng
  không ảnh hưởng độ chính xác, vì `sync()` tính lại từ đồng hồ thực.
- `TimerScreen` — chỉ vẽ, không giữ state buổi tập, đúng như `views/` bên PWA.
- `PhaseTheme` — màu và nhãn tiếng Việt, cổng sang từ `src/js/theme.js`. Trong
  đó `describeRepSet` giữ nguyên luật "pha nghỉ đếm theo hiệp SẮP tới". Đây là
  nguồn duy nhất của bảng màu: widget nhận sẵn `hex`/`label`/`icon` chứ không
  tự tra.
- `LiveActivityController` — dịch `EngineSnapshot` sang ContentState của widget
  và quyết định khi nào được đẩy cập nhật. Xem mục Live Activity.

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
khoá máy — nhờ vậy `Activity.update` gọi được khi chuyển pha. Đã chạy thật.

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

## Live Activity

Widget khoá màn hình + Dynamic Island. Ba mảnh:

```
BamGioShared/     ← biên dịch vào CẢ app lẫn widget
  WorkoutActivityAttributes.swift   ← hợp đồng dữ liệu giữa hai bên
  ColorHex.swift
BamGioWidget/     ← chỉ widget
  BamGioWidgetBundle.swift          ← @main
  WorkoutLiveActivity.swift         ← màn hình khoá + Dynamic Island
BamGio/
  LiveActivityController.swift      ← EngineSnapshot → ContentState
```

`BamGioShared` là `PBXFileSystemSynchronizedRootGroup` được liệt kê trong
`fileSystemSynchronizedGroups` của **hai** target — Xcode chịu cách này, khỏi
phải nhân đôi file.

### Luật quan trọng nhất: đừng cập nhật mỗi giây

Con số đếm ngược do `Text(timerInterval:pauseTime:countsDown:)` vẽ. Nó chạy
trong tiến trình của hệ thống, tính từ hai mốc `Date` tuyệt đối, nên app không
cần đụng vào. App chỉ đẩy `ContentState` mới khi có thứ đồng hồ tự đếm KHÔNG
biết: đổi pha, đổi màu, đổi Rep/Hiệp, tạm dừng, chạy tiếp, bỏ qua.

Việc lọc nằm gọn trong `LiveActivityController.apply(_:)`: dựng ContentState rồi
so với lần trước, khác mới đẩy. Nó được gọi 10 lần mỗi giây mà im lặng suốt cả
pha — vì mọi mốc `Date` bất biến trong một lần chạy (xem `Engine.originMs`).
Đã đo trên máy thật: log `liveactivitiesd` chỉ có đúng một `activity update` cho
mỗi lần chuyển pha, cách nhau đúng bằng độ dài pha.

Đừng gỡ lưới lọc đó ra rồi gọi `Activity.update` thẳng từ chỗ khác.

### Mốc Date

`EngineSnapshot` có sẵn `phaseInterval`, `workoutInterval` và `pauseDate`.

Mấy mốc này dựa trên `Engine.originMs`, tức `now() - elapsed`. Trong suốt một
lần chạy nó bằng `startTs - baseMs`, một hằng số, nên các Date **không nhảy**
giữa hai lần sync — kể cả sau khi app bị treo 200 giây rồi tỉnh lại. Trục chỉ
dịch ở đúng bốn chỗ: `load`, `reset`, `start` (chạy tiếp sau tạm dừng) và `skip`.

⚠️ `Engine(now:)` **phải trả epoch mili giây**. Tiêm đồng hồ đơn điệu kiểu
uptime vào là mọi mốc Date sai hết.

`staleDate` đặt bằng `phaseEnd` khi đang chạy, `nil` khi dừng: app không kịp đẩy
cập nhật thì hệ thống làm mờ widget, hơn là để nó đứng ở 0:00 và nói dối.

### Sống được lúc khoá máy

Đổi nhãn pha, màu, số Rep/Hiệp thì `Text(timerInterval:)` không lo được — phải
gọi `Activity.update`, mà muốn gọi được thì tiến trình phải còn sống. Nhờ
`UIBackgroundModes = audio` (vốn đã cần để bíp lúc khoá máy) nên nó rơi ra miễn
phí. Log xác nhận: *"Process is doing more than playing background media so is
permitted to update activity"*, và widget tự đổi từ TẬP sang NGHỈ trong lúc máy
đang khoá.

### Bẫy đã dính

⚠️ **`@preconcurrency import ActivityKit`.** `Activity` là class thường, không
`Sendable`, mà `update`/`end` lại là hàm async nonisolated — Swift 6 chặn thẳng
với *"sending 'activity' risks causing data races"*. Đừng chữa bằng cách bỏ
`@MainActor` hay rắc `nonisolated(unsafe)`; nới đúng một module là xong.

⚠️ **Đừng đặt `.frame(minWidth:)` trong `compactTrailing`.** Vùng Dynamic Island
rất hẹp; xin rộng hơn mức hệ thống cho thì cả khoang bị bỏ trống chứ không phải
chỉ co chữ lại.

⚠️ **Simulator KHÔNG hiện Dynamic Island.** SpringBoard trên simulator này chặn
hẳn: log ghi `SBSystemApertureCoordinator suppressionForSuppressSystemApertureCompletely`.
Triệu chứng dễ tưởng là bug của mình: sau khi người dùng bấm Allow, thanh trạng
thái (giờ, wifi, pin) biến mất và chỗ đó chỉ còn nền trống. Muốn biết widget có
đúng không thì đọc log `chronod` — thấy `SystemAperture:activity:<uuid>` và
`keyLineTintColor` là scene đã dựng và đã nhận nội dung. Xem thật thì phải cắm
máy thật.

ℹ️ iOS hỏi quyền **hai lần**: lần đầu "Allow Live Activities from Bấm giờ?" ngay
trên platter ở màn hình khoá, ít phút sau hỏi lại "…continue to allow?" với nút
"Always Allow". Chưa bấm Always Allow thì log còn ghi
`Authorization options type: First Permission`.

## Chạy test BamGioCore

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
