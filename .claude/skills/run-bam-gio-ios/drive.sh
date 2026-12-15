#!/bin/zsh
# Driver cho Bấm Giờ iOS: build, test logic, chạy UI test trên iPhone thật và lấy ảnh chụp.
# Chỉ iPhone thật — repo này không dùng iOS Simulator (xem AGENTS.md).
# Chạy từ thư mục gốc repo. Các lệnh xcodebuild/devicectl phải chạy NGOÀI sandbox của agent.
# Team ký lấy từ project (DEVELOPMENT_TEAM trong project.pbxproj).
set -euo pipefail

DEFAULT_TEST=testTypedValuesApplyWhenStartingImmediately
# Đặt BAMGIO_OUT riêng khi nhiều phiên/worktree chạy cùng lúc để không ghi đè nhau.
OUT=${BAMGIO_OUT:-/tmp/bamgio}
DEVICE_DD=$OUT/uitest-device   # derivedData cho bản ký + UI test
SHOTS=$OUT/shots               # ảnh chụp được xuất ra đây
RESULT=$OUT/run.xcresult
LOG=$OUT/run.log
XB=(xcodebuild -project BamGio.xcodeproj -scheme BamGio)

# Toàn bộ output xcodebuild vào log (rất nhiều nhiễu CoreSimulator vô hại vì máy đã gỡ
# runtime simulator); chỉ in dòng lỗi/kết quả. Trả về mã thoát của xcodebuild.
xb() {
  local log=$1 rc=0; shift
  mkdir -p "$OUT"
  "${XB[@]}" "$@" > "$log" 2>&1 || rc=$?
  grep -E 'error:|^Test Case|\*\* (BUILD|TEST)' "$log" || true
  return $rc
}

udid() {
  [[ -n ${BAMGIO_UDID:-} ]] && { print -r -- $BAMGIO_UDID; return }
  local id
  # Cột State: "available (paired)" / "connected"; không khớp "unavailable".
  # (JSON của devicectl không có trường tương ứng: tunnelState vẫn "disconnected" khi bảng báo available.)
  id=$(xcrun devicectl list devices 2>/dev/null | grep iPhone | grep -E '[[:space:]](available|connected)' \
        | grep -oE '[0-9A-F]{8}-[0-9A-F]{16}' | head -1 || true)
  [[ -n "$id" ]] || { echo "Không thấy iPhone available/connected (xcrun devicectl list devices)" >&2; exit 2; }
  print -r -- $id
}

# Xuất ảnh chụp từ .xcresult, đổi tên theo tên attachment (vd. typed-values-started.png).
export_shots() {
  [[ -d "$RESULT" ]] || { echo "Không có $RESULT (xcodebuild dừng trước khi chạy test)" >&2; return; }
  xcrun xcresulttool export attachments --path "$RESULT" --output-path "$SHOTS" --filter '*.png' >/dev/null || return
  [[ -f "$SHOTS/manifest.json" ]] || return
  jq -r '.[].attachments[] | [.exportedFileName, .suggestedHumanReadableName // ""] | @tsv' "$SHOTS/manifest.json" \
    | while IFS=$'\t' read -r file nice; do
        # Bỏ hậu tố "_<số>_<UUID>" mà xcresulttool thêm vào tên attachment; tên trùng thì giữ tên gốc.
        if [[ $nice =~ '^(.+)_[0-9]+_[0-9A-F-]{36}(\.[A-Za-z0-9]+)$' ]]; then nice=$match[1]$match[2]; fi
        if [[ -n $nice && ! -e $SHOTS/$nice ]]; then mv "$SHOTS/$file" "$SHOTS/$nice"; fi
      done
}

cmd=${1:-help}; shift || true
case "$cmd" in
  build)   # Kiểm tra biên dịch app + extension, không ký (không cần iPhone)
    xb "$OUT/build.log" -destination 'generic/platform=iOS' -derivedDataPath "$OUT/native-build" \
      CODE_SIGNING_ALLOWED=NO build ;;
  logic)   # Test logic Swift thuần (Shared/Workout.swift), chạy được cả trong sandbox
    out=${TMPDIR:-/tmp}/bamgio-logic
    mkdir -p "$out"
    xcrun swiftc -module-cache-path "$out/cache" Shared/Workout.swift Shared/SpokenWorkout.swift Tests/main.swift -o "$out/tests"
    "$out/tests" ;;
  device)  # In UDID iPhone đang dùng
    udid ;;
  prep)    # Chỉ ký + build app và BamGioUITests cho iPhone (ui đã tự làm bước này)
    xb "$OUT/prep.log" build-for-testing -destination "id=$(udid)" -derivedDataPath "$DEVICE_DD" \
      -allowProvisioningUpdates ;;
  ui)      # Build tăng dần + chạy một UI test trên iPhone rồi xuất ảnh chụp: ui [tênTest]
    id=$(udid); test=${1:-$DEFAULT_TEST}
    rm -rf "$RESULT" "$SHOTS"
    rc=0
    xb "$LOG" test -destination "id=$id" -derivedDataPath "$DEVICE_DD" -allowProvisioningUpdates \
      -collect-test-diagnostics never -only-testing:"BamGioUITests/BamGioUITests/$test" \
      -resultBundlePath "$RESULT" || rc=$?
    export_shots
    print -l -- $SHOTS/*.png(N)
    echo "log: $LOG  result: $RESULT  exit: $rc"
    exit $rc ;;
  *)
    echo "usage: drive.sh build | logic | device | prep | ui [testName]   (env: BAMGIO_UDID, BAMGIO_OUT)" ;;
esac
