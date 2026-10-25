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

- Xcode 27.x, tài khoản Apple ID (Team `8C9R47832Y`) đã đăng nhập trong Xcode.
- iPhone 17 đã ghép đôi, `available (paired)` trong `xcrun devicectl list devices`
  (cáp hoặc cùng Wi-Fi). Driver tự lấy UDID; ép bằng `BAMGIO_UDID=<udid>`.
- **Mọi lệnh `xcodebuild`/`devicectl` phải chạy ngoài sandbox của agent**
  (`dangerouslyDisableSandbox: true`). Chỉ `logic` chạy được trong sandbox.
- Trước khi chạy `ui`: **hỏi người dùng** — lệnh cài đè bản Debug lên iPhone cá
  nhân, mở app với `-uiTestReset` (xoá cấu hình + phiên đang lưu; không ghi Sức
  khỏe), chiếm màn hình ~40 giây. iPhone phải mở khoá, không ai chạm vào.

## Chạy (agent)

```sh
zsh .claude/skills/run-bam-gio-ios/drive.sh logic    # test logic Swift (~4 s) -> "Native workout tests passed"
zsh .claude/skills/run-bam-gio-ios/drive.sh build    # biên dịch app + extension, không ký -> "BUILD OK"
zsh .claude/skills/run-bam-gio-ios/drive.sh device   # in UDID iPhone
zsh .claude/skills/run-bam-gio-ios/drive.sh prep     # ký + build-for-testing cho iPhone -> "PREP OK (<udid>)" / "PREP FAILED"
zsh .claude/skills/run-bam-gio-ios/drive.sh ui       # prep + chạy luồng UI mặc định trên iPhone + xuất ảnh
```

`ui [tênTest]` chạy một test trong `BamGioUITests/BamGioUITests.swift`
(mặc định `testTypedValuesApplyWhenStartingImmediately`: gõ Reps/Sets/Work, bấm
Start, chụp màn hình bộ đếm). In ra đường dẫn ảnh, ví dụ
`/tmp/bamgio/shots/typed-values-started.png` — **mở ảnh bằng Read để xem**.
Log đầy đủ: `/tmp/bamgio/run.log`, kết quả: `/tmp/bamgio/run.xcresult`. Driver
trả về mã thoát của `xcodebuild` (in `exit: N`); dòng `** TEST EXECUTE SUCCEEDED **`
là kết quả đạt. Nhiều phiên/worktree chạy cùng lúc: đặt `BAMGIO_OUT=<thư mục riêng>`
(mặc định `/tmp/bamgio`) để không ghi đè ảnh/log của nhau.

`ui` luôn chạy `prep` trước (build tăng dần), nên luôn test đúng code hiện tại; build
lỗi thì dừng với `PREP FAILED`. Lần đầu với `BAMGIO_OUT` mới build lạnh, `ui` mất ~2,5 phút.

Test khác có sẵn: `testKeepScreenOnFollowsWorkoutState` (~1 phút),
`testIslandKeepsAdvancingForThreeMinutesAtHome` (~3,5 phút, đọc nhãn Island trên
SpringBoard), `testIslandRecoversAfterSiriInterruption`. Muốn chụp màn hình khác:
thêm một `func test…()` trong `BamGioUITests.swift` dùng helper
`setField`/`configure` và `attachScreenshot("tên")`, rồi `ui test…`. Ảnh lưu thành `<tên>.png`; tên trùng
thì giữ tên UUID gốc.
Phần tử ẩn `debug.idleTimer`, `debug.bgPublishes`, `debug.audioRestarts` (đọc
bằng `probe`) chỉ có khi app mở với `-uiTesting`.

PR chủ yếu sửa `WorkoutStore`, `CountdownAudio`, Live Activity: chạy `logic` +
`build` cho mọi thay đổi; chạy `ui` khi đổi giao diện/hành vi trên máy.

## Chạy (người)

Mở `BamGio.xcodeproj`, scheme **BamGio**, chọn iPhone, Run. Cài bản ký 7 ngày;
gia hạn tự động xem `README.md` (LaunchAgent `renew-device-signing.sh`).

## Gotchas

- Lần `ui` đầu tiên trên máy: test xong sau ~35 s nhưng `xcodebuild` treo thêm
  **~4 phút** trước khi in `TEST EXECUTE SUCCEEDED` (không có log gì). Các lần
  sau ~42 s tổng. Cứ chờ; đặt timeout ≥ 10 phút.
- `xcodebuild` trong sandbox fail với `BUILD FAILED` và `Error saving log ...
  LogStoreManifest.plist ... Operation not permitted` dù derivedData nằm trong
  `$TMPDIR` — không phải lỗi code, chạy lại ngoài sandbox.
- Hàng trăm dòng `CoreSimulatorService connection became invalid`,
  `simdiskimaged`, `DVTProvisioningProfileManager: Failed to load profile ...
  missing the required UUID`, `IDESchemeActionSDKRecord ... invalidDigitCount`
  là nhiễu vô hại (đã gỡ simulator); driver lọc bớt.
- Ảnh chụp chỉ lấy được qua `XCTAttachment` trong test; `xcrun xcresulttool
  export attachments` đặt tên file UUID, driver đổi theo tên attachment.
- Ảnh có thể hiện thanh "◀ Facebook" (app trước đó) ở góc trên — bình thường.
- Test `tearDown` tự bấm End nên buổi tập không còn chạy trên máy sau `ui`.

## Troubleshooting

- `Không thấy iPhone available/connected` → `xcrun devicectl list devices` (ngoài
  sandbox); iPhone `unavailable` qua Wi-Fi: xem mục Wi-Fi trong `README.md`.
- Ký lỗi "No Accounts" → đăng nhập lại Xcode > Settings > Accounts, chạy lại `prep`.
