#!/bin/zsh
# Driver cho Bấm Giờ iOS: build, test logic, chạy UI test trên iPhone thật và lấy ảnh chụp.
# Chỉ iPhone thật — repo này không dùng iOS Simulator (xem AGENTS.md).
# Chạy từ thư mục gốc repo. Các lệnh xcodebuild/devicectl phải chạy NGOÀI sandbox của agent.
set -euo pipefail

TEAM=8C9R47832Y
DEFAULT_TEST=testTypedValuesApplyWhenStartingImmediately
# Đặt BAMGIO_OUT riêng khi nhiều phiên/worktree chạy cùng lúc để không ghi đè nhau.
OUT=${BAMGIO_OUT:-/tmp/bamgio}
DEVICE_DD=$OUT/uitest-device   # derivedData cho bản ký + UI test
SHOTS=$OUT/shots               # ảnh chụp được xuất ra đây
RESULT=$OUT/run.xcresult
LOG=$OUT/run.log

# Lọc tiếng ồn CoreSimulator/provisioning vô hại (máy đã gỡ runtime simulator),
# kể cả các dòng tiếp nối của dictionary XPC mà chúng in ra.
quiet() {
  grep -v -E '(CoreSimulator|SimService|SimDisk|simdiskimaged|IDESimulator|iOSSimulator|DVTProvisioning|DVTFilePath|IDESchemeActionSDKRecord|IDELaunchParametersSnapshot|OS_xpc_error)|^[[:space:]]*("(XPCErrorDescription|developer_dir|set_path)"|request = |\}\)?\.?$)' || true
}

udid() {
  if [[ -n "${BAMGIO_UDID:-}" ]]; then echo "$BAMGIO_UDID"; return; fi
  local id
  # Cột State: "available (paired)" / "connected"; không khớp "unavailable".
  id=$(xcrun devicectl list devices 2>/dev/null | grep -E 'iPhone' | grep -E '[[:space:]](available|connected)' \
        | grep -oE '[0-9A-F]{8}-[0-9A-F]{16}' | head -1 || true)
  [[ -n "$id" ]] || { echo "Không thấy iPhone available/connected (xcrun devicectl list devices)" >&2; exit 2; }
  echo "$id"
}

# Ký + build-for-testing; dừng script nếu xcodebuild lỗi (không dùng .xctestrun cũ).
prep() {
  setopt localoptions noerrexit
  local id=$1 rc
  # Không thêm "|| true" sau pipeline: lệnh đó đặt lại $pipestatus.
  xcodebuild build-for-testing -project BamGio.xcodeproj -scheme BamGio -destination "id=$id" \
    -derivedDataPath "$DEVICE_DD" -allowProvisioningUpdates DEVELOPMENT_TEAM=$TEAM -quiet 2>&1 \
    | quiet | grep -v 'not stripping binary'
  rc=${pipestatus[1]}
  (( rc == 0 )) || { echo "PREP FAILED (xcodebuild exit $rc)" >&2; exit $rc; }
  echo "PREP OK ($id)"
}

# Xuất attachment từ .xcresult, đổi tên theo tên trong test (vd. typed-values-started.png).
export_shots() {
  [[ -d "$RESULT" ]] || { echo "Không có $RESULT (xcodebuild dừng trước khi chạy test)" >&2; return; }
  xcrun xcresulttool export attachments --path "$RESULT" --output-path "$SHOTS" >/dev/null || return
  local manifest=$SHOTS/manifest.json t=0 a file nice
  [[ -f "$manifest" ]] || return
  while plutil -extract "$t" raw "$manifest" >/dev/null 2>&1; do
    a=0
    while file=$(plutil -extract "$t.attachments.$a.exportedFileName" raw "$manifest" 2>/dev/null); do
      nice=$(plutil -extract "$t.attachments.$a.suggestedHumanReadableName" raw "$manifest" 2>/dev/null || true)
      # Bỏ hậu tố "_<số>_<UUID>" mà xcresulttool thêm vào tên attachment.
      nice=$(print -r -- "$nice" | sed -E 's/_[0-9]+_[0-9A-F-]{36}(\.[A-Za-z0-9]+)$/\1/')
      if [[ -n "$nice" && ! -e "$SHOTS/$nice" ]]; then mv "$SHOTS/$file" "$SHOTS/$nice"; fi
      a=$((a + 1))
    done
    t=$((t + 1))
  done
}

cmd=${1:-help}; shift || true
case "$cmd" in
  build)   # Kiểm tra biên dịch app + extension, không ký
    xcodebuild -project BamGio.xcodeproj -scheme BamGio -destination 'generic/platform=iOS' \
      -derivedDataPath "$OUT/native-build" CODE_SIGNING_ALLOWED=NO -quiet build 2>&1 | quiet
    echo "BUILD OK" ;;
  logic)   # Test logic Swift thuần (Shared/Workout.swift), chạy được cả trong sandbox
    out=${TMPDIR:-/tmp}/bamgio-logic
    mkdir -p "$out"
    xcrun swiftc -module-cache-path "$out/cache" Shared/Workout.swift Tests/main.swift -o "$out/tests"
    "$out/tests" ;;
  device)  # In UDID iPhone đang dùng
    udid ;;
  prep)    # Ký + build app và BamGioUITests cho iPhone
    prep "$(udid)" ;;
  ui)      # Build lại (tăng dần), chạy một UI test trên iPhone rồi xuất ảnh chụp: ui [tênTest]
    id=$(udid); test=${1:-$DEFAULT_TEST}
    prep "$id"
    rm -rf "$RESULT" "$SHOTS"
    set +e
    xcodebuild test-without-building -project BamGio.xcodeproj -scheme BamGio -destination "id=$id" \
      -derivedDataPath "$DEVICE_DD" -collect-test-diagnostics never \
      -only-testing:"BamGioUITests/BamGioUITests/$test" -resultBundlePath "$RESULT" > "$LOG" 2>&1
    rc=$?
    grep -E "^Test Case|error:|XCTAssert|\*\* TEST" "$LOG"
    export_shots
    set -e
    [[ -d "$SHOTS" ]] && ls -1 "$SHOTS" | grep -v manifest.json | sed "s|^|$SHOTS/|"
    echo "log: $LOG  result: $RESULT  exit: $rc"
    exit $rc ;;
  *)
    echo "usage: drive.sh build | logic | device | prep | ui [testName]   (env: BAMGIO_UDID, BAMGIO_OUT)" ;;
esac
