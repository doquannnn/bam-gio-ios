#!/bin/zsh
# Pipeline CI/CD chạy trên Mac cho Bấm Giờ iOS. Chỉ iPhone thật, không Simulator,
# không thư viện ngoài (không fastlane). Gọi lại driver của skill và script gia hạn,
# không chép logic của chúng.
#
# Quy trình (xem docs/ci-local.md):
#   verify    -> test logic + build không ký              (Claude chạy cho mọi thay đổi)
#   device    -> ký + build cho iPhone, không cài          (Claude chạy)
#   ui [test] -> XCUITest trên iPhone, cài đè bản Debug     (hỏi Quan trước)
#   candidate -> ký + cài bản thử của nhánh lên iPhone      (để Quan thử)
#   approve   -> Quan đồng ý: ghi lại commit đã thử         (chỉ Quan gọi/ra lệnh)
#   release   -> build bản chính từ origin/main và cài      (chỉ khi main = commit đã duyệt)
#   status    -> xem trạng thái
#
# Chạy từ gốc repo. Lệnh xcodebuild/devicectl phải chạy ngoài sandbox của agent.
set -euo pipefail

ROOT=${0:A:h:h}
cd "$ROOT"
DRIVE=$ROOT/.claude/skills/run-bam-gio-ios/drive.sh
RENEW=$ROOT/scripts/renew-device-signing.sh
# Thư mục log/build riêng để không ghi đè phiên khác đang dùng /tmp/bamgio.
export BAMGIO_OUT=${BAMGIO_OUT:-/tmp/bamgio-ci}
# Trạng thái pipeline nằm ngoài repo, để commit/checkout không làm mất.
STATE=${BAMGIO_CI_STATE:-$HOME/Library/Application Support/BamGio/ci}
VERIFIED=$STATE/verified        # mỗi file = tree hash đã qua verify
APPROVED=$STATE/approved        # "<commit> <tree> <thời điểm>" Quan đã đồng ý
mkdir -p "$VERIFIED" "$BAMGIO_OUT"

say()  { print -r -- "[ci] $*"; }
die()  { print -r -- "[ci] DỪNG: $*" >&2; exit 1; }
step() {  # step <tên> <lệnh...>: in một dòng kết quả cho mỗi bước
  local name=$1 t0=$SECONDS rc=0; shift
  say "▶ $name"
  "$@" || rc=$?
  if (( rc == 0 )); then say "✓ $name ($(( SECONDS - t0 )) s)"
  else say "✗ $name (exit $rc, $(( SECONDS - t0 )) s) — log trong $BAMGIO_OUT"; exit $rc; fi
}

head_commit() { git rev-parse HEAD; }
short_of()    { [[ -f $1 ]] && cut -c1-7 "$1" || print -r -- "-"; }
head_tree()   { git rev-parse 'HEAD^{tree}'; }
tree_dirty()  { [[ -n "$(git status --porcelain --untracked-files=no)" ]]; }

cmd=${1:-help}; shift || true
case "$cmd" in
  verify)
    step "Test logic Swift" zsh "$DRIVE" logic
    step "Build app + extension (không ký)" zsh "$DRIVE" build
    if tree_dirty; then
      say "Cây làm việc có thay đổi chưa commit: không ghi nhận verify cho commit nào."
    else
      touch "$VERIFIED/$(head_tree)"
      say "Đã ghi nhận verify cho $(git rev-parse --short HEAD)."
    fi ;;

  device)
    step "Ký + build cho iPhone" zsh "$DRIVE" prep ;;

  ui)
    step "UI test trên iPhone ${1:-(mặc định)}" zsh "$DRIVE" ui "$@" ;;

  candidate)
    # Bản thử cài đè lên app trên iPhone (cùng bundle ID với bản chính, giữ dữ liệu).
    # Lần gia hạn tự động kế tiếp sẽ cài lại bản chính từ main.
    tree_dirty && die "còn thay đổi chưa commit; commit trước để biết chính xác Quan đang thử commit nào."
    [[ -f "$VERIFIED/$(head_tree)" ]] || die "commit $(git rev-parse --short HEAD) chưa qua verify: chạy '$0 verify' trước."
    step "Ký + build cho iPhone" zsh "$DRIVE" prep
    udid=$(zsh "$DRIVE" device)
    app=$BAMGIO_OUT/uitest-device/Build/Products/Debug-iphoneos/BamGio.app
    [[ -d $app ]] || die "không thấy $app"
    step "Cài bản thử lên iPhone" xcrun devicectl device install app --device "$udid" "$app"
    print -r -- "$(head_commit)" > "$STATE/candidate"
    say "iPhone đang chạy bản thử $(git rev-parse --short HEAD) ($(git branch --show-current))."
    say "Quan thử xong và đồng ý thì: $0 approve" ;;

  approve)
    # Chỉ chạy khi chính Quan đồng ý bản thử. Ghi lại tree hash để so với main sau khi merge
    # (merge trên GitHub tạo commit mới nhưng nội dung phải giống hệt).
    tree_dirty && die "còn thay đổi chưa commit."
    want=$(cat "$STATE/candidate" 2>/dev/null || true)
    [[ "$want" == "$(head_commit)" ]] || die "HEAD $(git rev-parse --short HEAD) không phải bản thử đang cài (${${want:0:7}:-chưa có}). Chạy '$0 candidate' rồi thử lại."
    print -r -- "$(head_commit) $(head_tree) $(date '+%F %T')" > "$APPROVED"
    say "Đã ghi nhận Quan đồng ý $(git rev-parse --short HEAD)."
    say "Bước tiếp: merge nhánh vào main trên GitHub, rồi: $0 release" ;;

  release)
    # Bản chính luôn build từ origin/main (giống LaunchAgent gia hạn), nên phải merge trước.
    # Script này không bao giờ tự push hoặc merge main.
    [[ -f "$APPROVED" ]] || die "chưa có bản nào được Quan đồng ý (chạy approve sau khi Quan thử)."
    read -r ok_commit ok_tree _ < "$APPROVED"
    git fetch -q origin main
    main_tree=$(git rev-parse 'origin/main^{tree}')
    if [[ "$main_tree" != "$ok_tree" ]]; then
      die "origin/main ($(git rev-parse --short origin/main)) khác nội dung bản đã duyệt (${ok_commit:0:7}). Merge đúng bản đã duyệt vào main rồi chạy lại."
    fi
    [[ -x "$RENEW" ]] || chmod +x "$RENEW"
    say "▶ Build bản chính từ origin/main $(git rev-parse --short origin/main) và cài lên iPhone"
    say "  (dùng scripts/renew-device-signing.sh với FORCE=1; log: ~/Library/Logs/BamGio/renew.log)"
    renew_log=$HOME/Library/Logs/BamGio/renew.log
    before=$(wc -l < "$renew_log" 2>/dev/null || print 0)
    rc=0
    FORCE=1 REPORT_IMESSAGE=${REPORT_IMESSAGE:-0} zsh "$RENEW" || rc=$?
    new_lines=$(tail -n +$(( before + 1 )) "$renew_log" | grep -vE 'CoreSimulator|simdiskimaged|DVTProvisioningProfileManager|IDESchemeActionSDKRecord' || true)
    print -r -- "$new_lines" | tail -n 6 | sed 's/^/[renew] /'
    (( rc == 0 )) || die "gia hạn/cài bản chính thất bại (exit $rc), xem log ở trên."
    # Script gia hạn thoát 0 cả khi bỏ qua (vd. màn hình Mac khoá): phải thấy dòng đã cài.
    installed=$(print -r -- "$new_lines" | sed -n 's/.*Đã cài commit \([0-9a-f]*\),.*/\1/p' | tail -n 1)
    [[ -n "$installed" ]] || die "script gia hạn không cài gì (Mac khoá màn hình hoặc bỏ qua), xem log ở trên."
    [[ "$(git rev-parse origin/main)" == "$installed"* ]] \
      || die "đã cài $installed nhưng origin/main là $(git rev-parse --short origin/main) (main vừa đổi?)."
    print -r -- "$(git rev-parse origin/main) $(date '+%F %T')" > "$STATE/released"
    rm -f "$STATE/candidate"
    say "✓ iPhone đang chạy bản chính $(git rev-parse --short origin/main)." ;;

  status)
    say "HEAD:      $(git rev-parse --short HEAD) ($(git branch --show-current))$(tree_dirty && print ' + thay đổi chưa commit')"
    say "verify:    $([[ -f "$VERIFIED/$(head_tree)" ]] && print đạt || print chưa)"
    say "bản thử:   $(short_of "$STATE/candidate")"
    say "đã duyệt:  $(short_of "$APPROVED")"
    say "bản chính: $(short_of "$STATE/released")" ;;

  *)
    sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//' ;;
esac
