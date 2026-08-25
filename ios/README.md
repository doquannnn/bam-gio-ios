# App native (iOS)

Bản viết lại bằng SwiftUI. **PWA trong `src/` và `public/` không đụng tới** — nó
vẫn chạy trên Netlify như cũ và là đường lui khi profile ký có vấn đề.

## Tình trạng

| Phần | Trạng thái |
|---|---|
| `BamGioCore` — logic thuần (đếm giờ, dựng lịch, định dạng) | ✅ xong, đã đối chiếu với bản JS |
| Xcode project + giao diện SwiftUI | ⏳ chưa làm — cần cài Xcode |
| Âm thanh (`AVAudioSession`) | ⏳ chưa làm |
| Giữ màn hình sáng (`isIdleTimerDisabled`) | ⏳ chưa làm |
| Live Activity | ⏳ chưa làm |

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

### Chạy test

```bash
cd ios/BamGioCore && swift test
```

⚠️ **Cần Xcode đầy đủ.** Command Line Tools không kèm `Testing.framework` lẫn
`XCTest.framework`, nên `swift test` sẽ đỏ với lỗi `Library not loaded` cho tới
khi cài Xcode. `swift build` thì chạy bình thường.

Trong lúc chưa có Xcode, phần port đã được kiểm bằng cách khác: một kịch bản
801 dòng chạy song song trên cả Swift lẫn JS (9 cấu hình, 8 kịch bản engine,
toàn bộ sự kiện và snapshot) rồi diff — khớp từng ký tự. Bộ test Swift Testing
trong `Tests/` là bản chính thức, sẽ chạy được ngay khi Xcode xong.
