#!/bin/zsh
# Tự gia hạn chữ ký Personal Team (7 ngày) và cài đè lên iPhone qua Wi-Fi.
# Chạy định kỳ bằng LaunchAgent; cài bằng scripts/install-renew-agent.sh.
# Chỉ build khi bản đang cài còn dưới RENEW_BEFORE giây. Build từ nhánh BRANCH
# trên GitHub (bản clone riêng trong ~/Library/Caches), vì tiến trình nền không
# được macOS cho đọc ~/Desktop; thay đổi chưa push sẽ không có trong bản cài.
set -u

REPO_URL="${REPO_URL:-https://github.com/doquannnn/bam-gio-ios.git}"
BRANCH="${BRANCH:-main}"
DEVICE="${DEVICE:-00008150-0019256E1AE1401C}"
TEAM="${TEAM:-8C9R47832Y}"
RENEW_BEFORE="${RENEW_BEFORE:-259200}"   # 3 ngày
MIN_NEW_VALIDITY=432000                  # profile mới phải còn ít nhất 5 ngày
MAX_ATTEMPTS="${MAX_ATTEMPTS:-2}"        # số lần ký tối đa mỗi kỳ gia hạn
# Báo kết quả cuối (thành công / dừng thử) bằng một phiên Claude Code mới trong repo.
REPORT_CLAUDE="${REPORT_CLAUDE:-1}"
REPORT_DIR="${REPORT_DIR:-$HOME/Desktop/Personal/Application/bam-gio-ios}"
CLAUDE_BIN="${CLAUDE_BIN:-/opt/homebrew/bin/claude}"
# Gửi kết quả cuối qua iMessage tới địa chỉ ghi trong IMESSAGE_FILE (ngoài repo,
# để không đưa Apple ID lên GitHub). Không có file thì bỏ qua.
REPORT_IMESSAGE="${REPORT_IMESSAGE:-1}"
IMESSAGE_FILE="${IMESSAGE_FILE:-$HOME/Library/Application Support/BamGio/imessage-to}"
RESUME_CMD='FORCE=1 "$HOME/Library/Application Support/BamGio/renew-device-signing.sh"'

SUPPORT="$HOME/Library/Application Support/BamGio"
CACHE="$HOME/Library/Caches/BamGio"
STATE="$SUPPORT/installed-expiry"        # epoch hết hạn của bản đang cài
ATTEMPTS="$SUPPORT/renew-attempts"       # "<epoch hết hạn của kỳ> <số lần đã ký>"
LOG="$HOME/Library/Logs/BamGio/renew.log"
PROFILES="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
LOCK="$CACHE/renew.lock"

mkdir -p "$SUPPORT" "$CACHE" "${LOG:h}"
exec >>"$LOG" 2>&1

log() { print -r -- "$(date '+%F %T') $*"; }
notify() {
  /usr/bin/osascript -e "display notification \"$1\" with title \"Bấm Giờ – gia hạn chữ ký\"" >/dev/null 2>&1
}
report_claude() {
  (( REPORT_CLAUDE )) || return 0
  [[ -x "$CLAUDE_BIN" ]] || { log "Không thấy $CLAUDE_BIN, bỏ qua phiên Claude."; return 0; }
  local prompt="Thông báo tự động từ agent gia hạn chữ ký Bấm Giờ. Không dùng công cụ; tóm tắt lại cho người dùng bằng tiếng Việt trong 2-3 câu, nêu việc cần làm nếu có. Nội dung: $1"
  # launchd không cho đọc ~/Desktop nhưng vẫn cd được; claude -p chạy bình thường.
  if ( cd "$REPORT_DIR" 2>/dev/null || cd "$SUPPORT"
       /usr/bin/perl -e 'alarm shift; exec @ARGV' 180 \
         "$CLAUDE_BIN" -p "$prompt" --max-turns 1 --tools "" ) >/dev/null 2>&1; then
    log "Đã tạo phiên Claude báo kết quả."
  else
    log "Không tạo được phiên Claude báo kết quả."
  fi
}
report_imessage() {
  (( REPORT_IMESSAGE )) || return 0
  local to
  to=$(head -n 1 "$IMESSAGE_FILE" 2>/dev/null | tr -d '[:space:]')
  [[ -n "$to" ]] || return 0
  if /usr/bin/osascript - "$to" "Bấm Giờ – gia hạn chữ ký: $1" >/dev/null 2>&1 <<'APPLESCRIPT'
on run argv
  tell application "Messages"
    set svc to 1st account whose service type = iMessage
    send (item 2 of argv) to participant (item 1 of argv) of svc
  end tell
end run
APPLESCRIPT
  then
    log "Đã gửi iMessage báo kết quả."
  else
    log "Không gửi được iMessage báo kết quả."
  fi
}
profile_expiry() {
  /usr/bin/security cms -D -i "$1" 2>/dev/null \
    | /usr/bin/plutil -extract ExpirationDate raw -o - - 2>/dev/null \
    | xargs -I{} /bin/date -j -u -f '%Y-%m-%dT%H:%M:%SZ' {} +%s 2>/dev/null
}

if ! mkdir "$LOCK" 2>/dev/null; then
  # Lần chạy bị giết giữa chừng để lại khoá; tiến trình giữ khoá đã chết thì lấy lại.
  holder=$(cat "$LOCK/pid" 2>/dev/null)
  if [[ -n "$holder" ]] && kill -0 "$holder" 2>/dev/null; then
    log "Đang có lần chạy khác, bỏ qua."
    exit 0
  fi
  log "Gỡ khoá cũ của tiến trình đã dừng (${holder:-không rõ PID})."
fi
print -r -- $$ > "$LOCK/pid"
WORK=""
BACKUP=""
cleanup() {
  [[ -n "$WORK" ]] && rm -rf "$WORK"
  rm -rf "$LOCK"
}
trap cleanup EXIT

now=$(date +%s)
expiry=$(cat "$STATE" 2>/dev/null || echo 0)
remaining=$(( expiry - now ))
if [[ "${FORCE:-0}" != 1 ]] && (( remaining > RENEW_BEFORE )); then
  exit 0
fi

# Mỗi kỳ gia hạn (theo hạn của bản đang cài) chỉ ký tối đa MAX_ATTEMPTS lần; mất
# đăng nhập Apple ID thì dừng ngay sau lần đầu. FORCE=1 đặt lại bộ đếm.
attempt_expiry=0 attempts=0
[[ -f "$ATTEMPTS" ]] && read -r attempt_expiry attempts < "$ATTEMPTS"
[[ "$attempt_expiry" == <-> && "$attempts" == <-> ]] || attempt_expiry=0 attempts=0
[[ "$attempt_expiry" == "$expiry" ]] || attempts=0
[[ "${FORCE:-0}" == 1 ]] && attempts=0
(( attempts >= MAX_ATTEMPTS )) && exit 0   # đã dừng thử và đã báo; chờ FORCE=1
log "Bản đang cài còn $(( remaining / 3600 )) giờ, bắt đầu gia hạn (lần $(( attempts + 1 ))/$MAX_ATTEMPTS)."

expiry_text() { (( expiry > 0 )) && date -r "$expiry" '+%d/%m %H:%M' || print -r -- "không rõ"; }

fail() {
  log "Lỗi: $1"
  if [[ -n "$BACKUP" ]] && [[ -z "$(print -l "$PROFILES"/*.mobileprovision(N))" ]]; then
    mv "$BACKUP"/*.mobileprovision "$PROFILES"/ 2>/dev/null && log "Đã khôi phục profile cũ."
  fi
  if (( ! ${COUNTED:-1} )); then
    # Chưa ký gì (vd. iPhone không kết nối): không tính lần thử, lượt sau thử lại.
    (( remaining < 86400 )) && notify "Chưa gia hạn được: $1. Sẽ thử lại sau."
    exit 1
  fi
  # Lỗi cần người dùng xử lý (URGENT=1) thì thử lại cũng vô ích: dừng luôn.
  (( ${URGENT:-0} )) && attempts=$MAX_ATTEMPTS || attempts=$(( attempts + 1 ))
  print -r -- "$expiry $attempts" > "$ATTEMPTS"
  if (( attempts < MAX_ATTEMPTS )); then
    log "Sẽ thử lại ở lượt sau (đã thử $attempts/$MAX_ATTEMPTS)."
    exit 1
  fi
  log "Dừng tự gia hạn kỳ này. Xử lý xong chạy: $RESUME_CMD"
  notify "Chưa gia hạn được: $1. Đã dừng tự thử, xem phiên Claude/log."
  report_imessage "❌ THẤT BẠI: $1. Đã dừng tự thử kỳ này; bản đang cài hết hạn $(expiry_text). Xử lý xong chạy lại với FORCE=1."
  report_claude "Gia hạn chữ ký THẤT BẠI: $1. Agent đã dừng tự thử cho kỳ này. Bản đang cài hết hạn $(expiry_text). Sau khi xử lý, chạy lệnh: $RESUME_CMD (log: ~/Library/Logs/BamGio/renew.log)."
  exit 1
}

device_reachable() {
  # "connected" (đã có tunnel, thường khi cắm cáp) vẫn cài được như "available".
  /usr/bin/xcrun devicectl list devices 2>/dev/null | grep "$DEVICE" | grep -qE "available|connected"
}
device_reachable || COUNTED=0 fail "iPhone không kết nối được với Mac"

# Xcode không còn tài khoản thì build chắc chắn hỏng; báo ngay, không đụng profile.
if ! /usr/bin/defaults read com.apple.dt.Xcode DVTDeveloperAccountManagerAppleIDLists 2>/dev/null \
    | grep -q identifier; then
  URGENT=1
  fail "Xcode mất đăng nhập Apple ID, mở Xcode > Settings > Accounts để đăng nhập lại"
fi

MIRROR="$CACHE/repo.git"
if [[ ! -d "$MIRROR" ]]; then
  /usr/bin/git clone -q --bare "$REPO_URL" "$MIRROR" || fail "không clone được repo"
fi
/usr/bin/git -C "$MIRROR" fetch -q origin "+refs/heads/${BRANCH}:refs/heads/${BRANCH}" \
  || log "Không fetch được GitHub, dùng commit đã có."
WORK=$(mktemp -d "$CACHE/src.XXXXXX")
/usr/bin/git -C "$MIRROR" archive "$BRANCH" | tar -x -C "$WORK" || fail "không lấy được mã nguồn nhánh $BRANCH"
commit=$(/usr/bin/git -C "$MIRROR" rev-parse --short "$BRANCH")

# Xcode dùng lại profile còn hạn; chuyển profile cũ ra chỗ khác để buộc tạo mới.
BACKUP="$CACHE/profile-backup/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BACKUP"
mv "$PROFILES"/*.mobileprovision "$BACKUP"/ 2>/dev/null

# Build cho iOS chung để không phụ thuộc iPhone đang mở khoá; profile Personal
# Team vẫn gồm iPhone đã đăng ký.
BUILD_LOG="$WORK/xcodebuild.log"
/usr/bin/xcrun xcodebuild -project "$WORK/BamGio.xcodeproj" -scheme BamGio \
  -destination "generic/platform=iOS" -derivedDataPath "$CACHE/renew-build" \
  -allowProvisioningUpdates DEVELOPMENT_TEAM="$TEAM" build -quiet >"$BUILD_LOG" 2>&1
build_status=$?
cat "$BUILD_LOG"
if (( build_status != 0 )); then
  # Xcode mất đăng nhập Apple ID thì thử lại cũng vô ích, phải báo ngay.
  if grep -qE 'No Accounts|DVTDeveloperAccountCredentialsError|Invalid credentials in keychain' "$BUILD_LOG"; then
    URGENT=1
    fail "Xcode mất đăng nhập Apple ID, mở Xcode > Settings > Accounts để đăng nhập lại"
  fi
  fail "build/ký thất bại (commit $commit)"
fi

APP="$CACHE/renew-build/Build/Products/Debug-iphoneos/BamGio.app"
new_expiry=$(profile_expiry "$APP/embedded.mobileprovision")
for ext in "$APP"/PlugIns/*.appex(N); do
  e=$(profile_expiry "$ext/embedded.mobileprovision")
  (( e < new_expiry )) && new_expiry=$e
done
(( ${new_expiry:-0} - now >= MIN_NEW_VALIDITY )) || fail "profile mới không được gia hạn"

for attempt in 1 2 3 4 5; do
  if device_reachable && /usr/bin/xcrun devicectl device install app --device "$DEVICE" "$APP"; then
    print -r -- "$new_expiry" > "$STATE"
    rm -f "$ATTEMPTS"
    until_text=$(date -r "$new_expiry" '+%d/%m %H:%M')
    log "Đã cài commit $commit, hạn mới $until_text."
    notify "Đã gia hạn tới $until_text (commit $commit)."
    report_imessage "✅ Thành công: đã cài commit $commit lên iPhone, hạn mới $until_text."
    report_claude "Gia hạn chữ ký THÀNH CÔNG: đã cài commit $commit lên iPhone, hạn mới $until_text."
    exit 0
  fi
  sleep 60
done
fail "không cài được lên iPhone"
