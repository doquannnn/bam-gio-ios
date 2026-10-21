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

SUPPORT="$HOME/Library/Application Support/BamGio"
CACHE="$HOME/Library/Caches/BamGio"
STATE="$SUPPORT/installed-expiry"        # epoch hết hạn của bản đang cài
LOG="$HOME/Library/Logs/BamGio/renew.log"
PROFILES="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
LOCK="$CACHE/renew.lock"

mkdir -p "$SUPPORT" "$CACHE" "${LOG:h}"
exec >>"$LOG" 2>&1

log() { print -r -- "$(date '+%F %T') $*"; }
notify() {
  /usr/bin/osascript -e "display notification \"$1\" with title \"Bấm Giờ – gia hạn chữ ký\"" >/dev/null 2>&1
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
log "Bản đang cài còn $(( remaining / 3600 )) giờ, bắt đầu gia hạn."

fail() {
  log "Lỗi: $1"
  if [[ -n "$BACKUP" ]] && [[ -z "$(print -l "$PROFILES"/*.mobileprovision(N))" ]]; then
    mv "$BACKUP"/*.mobileprovision "$PROFILES"/ 2>/dev/null && log "Đã khôi phục profile cũ."
  fi
  # Lỗi cần người dùng xử lý (URGENT=1) báo ngay; lỗi khác chỉ báo khi sắp hết
  # hạn, các lần trước đó sẽ tự thử lại.
  (( ${URGENT:-0} || remaining < 86400 )) && notify "Chưa gia hạn được: $1. Sẽ thử lại sau."
  exit 1
}

device_reachable() {
  # "connected" (đã có tunnel, thường khi cắm cáp) vẫn cài được như "available".
  /usr/bin/xcrun devicectl list devices 2>/dev/null | grep "$DEVICE" | grep -qE "available|connected"
}
device_reachable || fail "iPhone không kết nối được với Mac"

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
    until_text=$(date -r "$new_expiry" '+%d/%m %H:%M')
    log "Đã cài commit $commit, hạn mới $until_text."
    notify "Đã gia hạn tới $until_text (commit $commit)."
    exit 0
  fi
  sleep 60
done
fail "không cài được lên iPhone"
