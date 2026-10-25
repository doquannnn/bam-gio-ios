#!/bin/zsh
# Driver cho Bấm Giờ iOS: build, test logic, chạy UI test trên iPhone thật và lấy ảnh chụp.
# Chỉ iPhone thật — repo này không dùng iOS Simulator (xem AGENTS.md).
# Chạy từ thư mục gốc repo. Các lệnh xcodebuild/devicectl phải chạy NGOÀI sandbox của agent.
set -euo pipefail

TEAM=8C9R47832Y
DEVICE_DD=/tmp/bamgio-uitest-device      # derivedData cho bản ký + UI test
SHOTS=/tmp/bamgio-shots                  # ảnh chụp được xuất ra đây
RESULT=/tmp/bamgio-run.xcresult
DEFAULT_TEST=testTypedValuesApplyWhenStartingImmediately

# Lọc tiếng ồn CoreSimulator/provisioning vô hại (máy đã gỡ runtime simulator).
quiet() {
  grep -v -E 'CoreSimulator|SimService|SimDisk|simdiskimaged|IDESimulator|iOSSimulator|DVTProvisioning|DVTFilePath|IDESchemeActionSDKRecord|IDELaunchParametersSnapshot|OS_xpc_error|XPCErrorDescription|string cache|request =|set_path|developer_dir|^\}\)?|^\}' || true
}

udid() {
  if [[ -n "${BAMGIO_UDID:-}" ]]; then echo "$BAMGIO_UDID"; return; fi
  local id
  id=$(xcrun devicectl list devices 2>/dev/null | grep -E 'iPhone' | grep -E 'available|connected' \
        | grep -oE '[0-9A-F]{8}-[0-9A-F]{16}' | head -1 || true)
  [[ -n "$id" ]] || { echo "Không thấy iPhone available/connected (xcrun devicectl list devices)" >&2; exit 2; }
  echo "$id"
}

cmd=${1:-help}; shift || true
case "$cmd" in
  build)   # Kiểm tra biên dịch app + extension, không ký
    xcodebuild -project BamGio.xcodeproj -scheme BamGio -destination 'generic/platform=iOS' \
      -derivedDataPath /tmp/bamgio-native-build CODE_SIGNING_ALLOWED=NO -quiet build 2>&1 | quiet
    echo "BUILD OK" ;;
  logic)   # Test logic Swift thuần (Shared/Workout.swift), chạy được cả trong sandbox
    out=${TMPDIR:-/tmp}/bamgio-logic
    mkdir -p "$out"
    xcrun swiftc -module-cache-path "$out/cache" Shared/Workout.swift Tests/main.swift -o "$out/tests"
    "$out/tests" ;;
  device)  # In UDID iPhone đang dùng
    udid ;;
  prep)    # Ký + build app và BamGioUITests cho iPhone (chạy lại sau mỗi lần sửa code)
    id=$(udid)
    xcodebuild build-for-testing -project BamGio.xcodeproj -scheme BamGio -destination "id=$id" \
      -derivedDataPath "$DEVICE_DD" -allowProvisioningUpdates DEVELOPMENT_TEAM=$TEAM -quiet 2>&1 \
      | quiet | grep -v 'not stripping binary' || true
    ls "$DEVICE_DD"/Build/Products/*.xctestrun >/dev/null && echo "PREP OK ($id)" ;;
  ui)      # Chạy một UI test trên iPhone rồi xuất ảnh chụp: ui [tênTest]
    id=$(udid); test=${1:-$DEFAULT_TEST}
    ls "$DEVICE_DD"/Build/Products/*.xctestrun >/dev/null 2>&1 || "$0" prep
    rm -rf "$RESULT" "$SHOTS"
    set +e
    xcodebuild test-without-building -project BamGio.xcodeproj -scheme BamGio -destination "id=$id" \
      -derivedDataPath "$DEVICE_DD" -collect-test-diagnostics never \
      -only-testing:"BamGioUITests/BamGioUITests/$test" -resultBundlePath "$RESULT" > /tmp/bamgio-run.log 2>&1
    rc=$?
    set -e
    grep -E "^Test Case|error:|XCTAssert|\*\* TEST" /tmp/bamgio-run.log || true
    xcrun xcresulttool export attachments --path "$RESULT" --output-path "$SHOTS" >/dev/null
    # Đổi tên ảnh theo tên attachment trong test (vd. typed-values-started.png)
    grep -E '"(exportedFileName|suggestedHumanReadableName)"' "$SHOTS/manifest.json" \
      | sed -E 's/.*: "([^"]+)".*/\1/' | paste - - | while IFS=$'\t' read -r file nice; do
        mv "$SHOTS/$file" "$SHOTS/${nice%%_[0-9]*_*}.${file##*.}" 2>/dev/null || true
      done
    ls -1 "$SHOTS" | grep -v manifest.json | sed "s|^|$SHOTS/|"
    echo "log: /tmp/bamgio-run.log  result: $RESULT"
    exit $rc ;;
  *)
    echo "usage: drive.sh build | logic | device | prep | ui [testName]" ;;
esac
