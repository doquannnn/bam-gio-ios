# CI/CD local trên Mac

`scripts/ci-local.sh` là pipeline chạy trên Mac của người dùng, nơi có Xcode đăng
nhập Apple ID và iPhone đã ghép đôi. Không dùng iOS Simulator, không dùng fastlane
hay thư viện ngoài (xem `AGENTS.md`). Script chỉ gọi lại driver của skill
(`.claude/skills/run-bam-gio-ios/drive.sh`) và script gia hạn
(`scripts/renew-device-signing.sh`), không chép logic của chúng.

Phần chạy trên GitHub Actions (cloud) chỉ làm được bước không cần iPhone; các bước
ký và cài lên máy luôn chạy ở đây.

## Quy trình

Quy tắc dự án: Claude test trước, người dùng thử trên iPhone và đồng ý rồi mới build
bản chính.

| Bước | Lệnh | Ai chạy | Cần iPhone |
|---|---|---|---|
| 1. Kiểm tra | `scripts/ci-local.sh verify` | Claude, mọi thay đổi | Không |
| 2. Ký cho máy | `scripts/ci-local.sh device` | Claude | Có (không cài) |
| 3. UI test | `scripts/ci-local.sh ui [tênTest]` | Claude, sau khi hỏi | Có, cài đè + `-uiTestReset` |
| 4. Bản thử | `scripts/ci-local.sh candidate` | Claude | Có, cài đè |
| 5. Đồng ý | `scripts/ci-local.sh approve` | Chỉ khi người dùng đồng ý | Không |
| 6. Merge | merge PR vào `main` trên GitHub | Người dùng | Không |
| 7. Bản chính | `scripts/ci-local.sh release` | Claude hoặc người dùng | Có, cài đè |

`scripts/ci-local.sh status` in commit hiện tại, đã verify chưa, bản thử, bản đã duyệt
và bản chính đang cài.

## Các cổng chặn

- `verify` chỉ ghi nhận khi cây làm việc không có thay đổi chưa commit (theo tree hash).
- `candidate` từ chối commit chưa qua `verify` hoặc còn thay đổi chưa commit.
- `approve` chỉ nhận đúng commit đang cài làm bản thử.
- `release` chỉ chạy khi nội dung `origin/main` giống hệt bản đã duyệt (so tree hash,
  nên merge commit trên GitHub vẫn khớp nếu không thêm thay đổi). Script không bao giờ
  push hay merge `main`.
- `release` dùng `renew-device-signing.sh` với `FORCE=1` (build từ `origin/main`, ký
  profile 7 ngày mới, cài qua cáp/Wi-Fi), giống hệt LaunchAgent gia hạn, nên bản gia
  hạn sau đó vẫn là cùng code. Mac phải mở khoá màn hình; script báo lỗi nếu bước gia
  hạn bỏ qua mà không cài. iMessage mặc định tắt khi chạy tay (`REPORT_IMESSAGE=1` để bật).

## Lưu ý

- Bản thử và bản chính cùng bundle ID: cài bản thử sẽ đè app đang dùng (giữ dữ liệu).
  Lần gia hạn tự động kế tiếp (khi còn dưới 3 ngày) cài lại bản chính từ `main`.
- Trạng thái lưu ở `~/Library/Application Support/BamGio/ci` (đổi bằng
  `BAMGIO_CI_STATE`). Log và build ở `/tmp/bamgio-ci` (đổi bằng `BAMGIO_OUT`) để không
  ghi đè phiên khác dùng `/tmp/bamgio`.
- Agent phải chạy các bước có `xcodebuild`/`devicectl` ngoài sandbox.
