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
  log "Đang có lần chạy khác, bỏ qua."
  exit 0
fi
WORK=""
BACKUP=""
cleanup() {
  [[ -n "$WORK" ]] && rm -rf "$WORK"
  rmdir "$LOCK" 2>/dev/null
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
  if [[ -n "$BACKUP" ]] && ! ls "$PROFILES"/*.mobileprovision >/dev/null 2>&1; then
    mv "$BACKUP"/*.mobileprovision "$PROFILES"/ 2>/dev/null && log "Đã khôi phục profile cũ."
  fi
  # Chỉ làm phiền khi sắp hết hạn; các lần trước đó sẽ tự thử lại.
  (( remaining < 86400 )) && notify "Chưa gia hạn được: $1. Sẽ thử lại sau."
  exit 1
}

if ! /usr/bin/xcrun devicectl list devices 2>/dev/null | grep "$DEVICE" | grep -q "available"; then
  fail "iPhone không kết nối được qua Wi-Fi"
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

/usr/bin/xcrun xcodebuild -project "$WORK/BamGio.xcodeproj" -scheme BamGio \
  -destination "id=$DEVICE" -derivedDataPath "$CACHE/renew-build" \
  -allowProvisioningUpdates DEVELOPMENT_TEAM="$TEAM" build -quiet \
  || fail "build/ký thất bại (commit $commit)"

APP="$CACHE/renew-build/Build/Products/Debug-iphoneos/BamGio.app"
new_expiry=$(profile_expiry "$APP/embedded.mobileprovision")
for ext in "$APP"/PlugIns/*.appex(N); do
  e=$(profile_expiry "$ext/embedded.mobileprovision")
  (( e < new_expiry )) && new_expiry=$e
done
(( ${new_expiry:-0} - now >= MIN_NEW_VALIDITY )) || fail "profile mới không được gia hạn"

for attempt in 1 2 3; do
  if /usr/bin/xcrun devicectl device install app --device "$DEVICE" "$APP"; then
    print -r -- "$new_expiry" > "$STATE"
    until_text=$(date -r "$new_expiry" '+%d/%m %H:%M')
    log "Đã cài commit $commit, hạn mới $until_text."
    notify "Đã gia hạn tới $until_text (commit $commit)."
    exit 0
  fi
  sleep 30
done
fail "không cài được lên iPhone"
