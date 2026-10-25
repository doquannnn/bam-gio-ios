---
name: run-bam-gio-ios
description: Build, run, test, drive and screenshot the Bấm Giờ (BamGio) iOS app on the real iPhone — compile check, Swift logic tests, signed install + XCUITest flow on device, export screenshots. Use when asked to run/start/launch the app, take a screenshot, verify a change on the iPhone, or run the UI/logic tests. Device only, never the iOS Simulator.
---

# Chạy Bấm Giờ iOS (chỉ iPhone thật)

App SwiftUI + extension Live Activity. **Không dùng iOS Simulator** (máy đã gỡ
runtime, boot simulator làm treo máy — xem `AGENTS.md`). Cách điều khiển app là
XCUITest (`BamGioUITests`) chạy trên iPhone thật qua `xcodebuild`, rồi xuất ảnh
chụp từ `.xcresult`. Toàn bộ nằm trong driver
`.claude/skills/run-bam-gio-ios/drive.sh` (đường dẫn tính từ gốc repo).

## Điều kiện

- Xcode 27.x, tài khoản Apple ID của Team ký trong project (`DEVELOPMENT_TEAM`) đã
  đăng nhập trong Xcode.
- iPhone 17 đã ghép đôi, `available (paired)` trong `xcrun devicectl list devices`
  (cáp hoặc cùng Wi-Fi). Driver tự lấy UDID mỗi lệnh (~1-3 s); ép/đỡ gọi lại bằng
  `BAMGIO_UDID=<udid>` (lấy từ `device`).
- **Mọi lệnh `xcodebuild`/`devicectl` phải chạy ngoài sandbox của agent**
  (`dangerouslyDisableSandbox: true`). Chỉ `logic` chạy được trong sandbox.
- Trước khi chạy `ui`: **hỏi người dùng** — lệnh cài đè bản Debug lên iPhone cá
  nhân, mở app với `-uiTestReset` (xoá cấu hình + phiên đang lưu; không ghi Sức
  khỏe), chiếm màn hình ~40 giây. iPhone phải mở khoá, không ai chạm vào.

## Chạy (agent)

```sh
zsh .claude/skills/run-bam-gio-ios/drive.sh logic    # test logic Swift (~4 s) -> "Native workout tests passed"
zsh .claude/skills/run-bam-gio-ios/drive.sh build    # biên dịch app + extension, không ký -> "** BUILD SUCCEEDED **"
zsh .claude/skills/run-bam-gio-ios/drive.sh device   # in UDID iPhone
zsh .claude/skills/run-bam-gio-ios/drive.sh prep     # chỉ ký + build cho iPhone -> "** TEST BUILD SUCCEEDED **"
zsh .claude/skills/run-bam-gio-ios/drive.sh ui       # build tăng dần + chạy luồng UI mặc định trên iPhone + xuất ảnh
```

`ui [tênTest]` chạy một test trong `BamGioUITests/BamGioUITests.swift`
(mặc định `testTypedValuesApplyWhenStartingImmediately`: gõ Reps/Sets/Work, bấm
Start, chụp màn hình bộ đếm). In ra đường dẫn ảnh, ví dụ
`/tmp/bamgio/shots/typed-values-started.png` — **mở ảnh bằng Read để xem**.
Log đầy đủ: `/tmp/bamgio/run.log`, kết quả: `/tmp/bamgio/run.xcresult`. Driver
trả về mã thoát của `xcodebuild` (in `exit: N`); dòng `** TEST SUCCEEDED **` là kết
quả đạt. Driver chỉ in dòng `error:`/`Test Case`/`** … **`; toàn bộ output ở log
(`$OUT/build.log`, `prep.log`, `run.log`). Nhiều phiên/worktree chạy cùng lúc: đặt `BAMGIO_OUT=<thư mục riêng>`
(mặc định `/tmp/bamgio`) để không ghi đè ảnh/log của nhau.

`ui` dùng `xcodebuild test` nên tự build tăng dần — luôn test đúng code hiện tại;
không cần chạy `prep` trước (chỉ tốn thêm một lần build). Build lỗi thì `ui` in dòng
`error:` và thoát khác 0. Lần đầu với `BAMGIO_OUT` mới build lạnh, `ui` mất ~2,5 phút;
lần sau ~80 s.

Test khác có sẵn: `testKeepScreenOnFollowsWorkoutState` (~1 phút),
`testIslandKeepsAdvancingForThreeMinutesAtHome` (~3,5 phút, đọc nhãn Island trên
SpringBoard), `testIslandRecoversAfterSiriInterruption`. Muốn chụp màn hình khác:
thêm một `func test…()` trong `BamGioUITests.swift` dùng helper
`setField`/`configure` và `attachScreenshot("tên")`, rồi `ui test…`. Ảnh lưu thành `<tên>.png`; tên trùng
thì giữ tên UUID gốc.
Phần tử ẩn `debug.idleTimer`, `debug.bgPublishes`, `debug.audioRestarts` (đọc
trong test bằng helper `probe(_:)` của `BamGioUITests.swift`, không phải lệnh driver)
chỉ có khi app mở với `-uiTesting`.

PR chủ yếu sửa `WorkoutStore`, `CountdownAudio`, Live Activity: chạy `logic` cho mọi thay đổi;
thêm `ui` khi đổi giao diện/hành vi trên máy, nếu không thì `build` (không cần cả hai:
`ui` đã biên dịch cùng các target).

## Chạy (người)

Mở `BamGio.xcodeproj`, scheme **BamGio**, chọn iPhone, Run. Cài bản ký 7 ngày;
gia hạn tự động xem `README.md` (LaunchAgent `renew-device-signing.sh`).

## Gotchas

- Lần `ui` đầu tiên trên máy: test xong sau ~35 s nhưng `xcodebuild` treo thêm
  **~4 phút** trước khi in kết quả (không có log gì). Các lần sau nhanh hơn. Cứ chờ; đặt timeout ≥ 10 phút.
- `xcodebuild` trong sandbox fail với `BUILD FAILED` và `Error saving log ...
  LogStoreManifest.plist ... Operation not permitted` dù derivedData nằm trong
  `$TMPDIR` — không phải lỗi code, chạy lại ngoài sandbox.
- Hàng trăm dòng `CoreSimulatorService connection became invalid`,
  `simdiskimaged`, `DVTProvisioningProfileManager: Failed to load profile ...
  missing the required UUID`, `IDESchemeActionSDKRecord ... invalidDigitCount`
  là nhiễu vô hại (đã gỡ simulator); driver chỉ ghi chúng vào log, không in ra.
- Ảnh chụp chỉ lấy được qua `XCTAttachment` trong test; `xcrun xcresulttool
  export attachments` đặt tên file UUID, driver đổi theo tên attachment (chỉ `*.png`).
- Ảnh có thể hiện thanh "◀ Facebook" (app trước đó) ở góc trên — bình thường.
- Test `tearDown` tự bấm End nên buổi tập không còn chạy trên máy sau `ui`.

## Troubleshooting

- `Không thấy iPhone available/connected` → `xcrun devicectl list devices` (ngoài
  sandbox); iPhone `unavailable` qua Wi-Fi: xem mục Wi-Fi trong `README.md`.
- Ký lỗi "No Accounts" → đăng nhập lại Xcode > Settings > Accounts, chạy lại `prep`.
