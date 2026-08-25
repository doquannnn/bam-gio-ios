# App native (iOS)

Bản viết lại bằng SwiftUI. **PWA trong `src/` và `public/` không đụng tới** — nó
vẫn chạy trên Netlify như cũ và là đường lui khi profile ký có vấn đề.

## Tình trạng

| Phần | Trạng thái |
|---|---|
| `BamGioCore` — logic thuần (đếm giờ, dựng lịch, định dạng) | ✅ xong, đã đối chiếu với bản JS |
| Mốc `Date` cho Live Activity | ✅ xong |
| Xcode project + giao diện SwiftUI | ⏳ chưa làm — cần cài Xcode |
| Âm thanh (`AVAudioSession`) | ⏳ chưa làm |
| Giữ màn hình sáng (`isIdleTimerDisabled`) | ⏳ chưa làm |
| Widget Live Activity (`ActivityAttributes`) | ⏳ chưa làm — target riêng, cần Xcode |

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
