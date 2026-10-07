#!/bin/zsh
# Vẽ các phương án icon từ token design system.
#   scripts/render-app-icons.sh                      -> ảnh 1024 mỗi phương án vào design/app-icons
#   scripts/render-app-icons.sh --install <phương án> -> ghi đủ cỡ vào AppIcon.appiconset
set -euo pipefail
cd "${0:A:h}/.."
bin="$(mktemp -d)/render-app-icons"
xcrun swiftc -parse-as-library -O \
  Shared/BamDesign.swift Shared/Workout.swift scripts/render-app-icons.swift -o "$bin"
if [[ "${1:-}" == "--install" ]]; then
  "$bin" --install "${2:?Thiếu tên phương án}" BamGio/Assets.xcassets/AppIcon.appiconset
else
  "$bin" "${1:-design/app-icons}"
fi
