#!/usr/bin/env bash
# Test logic Swift (Shared/Workout.swift + Tests/main.swift), chỉ cần Foundation.
# Có swiftc thì dùng luôn (macOS: xcrun swiftc); không có thì chạy trong Docker
# image swift chính thức (Linux/cloud). Kết quả đạt: "Native workout tests passed".
set -euo pipefail
cd "$(dirname "$0")/../.."
out=${TMPDIR:-/tmp}/bamgio-native-tests
cache=${TMPDIR:-/tmp}/bamgio-swift-cache
srcs=(Shared/Workout.swift Tests/main.swift)

if command -v xcrun >/dev/null; then
  xcrun swiftc -module-cache-path "$cache" "${srcs[@]}" -o "$out"
  "$out"
elif command -v swiftc >/dev/null; then
  swiftc -module-cache-path "$cache" "${srcs[@]}" -o "$out"
  "$out"
elif command -v docker >/dev/null; then
  image=${SWIFT_IMAGE:-swift:6.1-noble}
  docker run --rm -v "$PWD":/src:ro -w /src "$image" \
    bash -c "swiftc ${srcs[*]} -o /tmp/t && /tmp/t"
else
  echo "error: cần swiftc, xcrun hoặc docker" >&2
  exit 1
fi
