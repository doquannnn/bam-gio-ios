#!/bin/zsh
# Cài/cập nhật LaunchAgent tự gia hạn chữ ký. Chạy lại sau khi sửa script.
set -eu
DIR="$(cd "$(dirname "$0")" && pwd)"
SUPPORT="$HOME/Library/Application Support/BamGio"
AGENT="$HOME/Library/LaunchAgents/com.doquan.bamgio.renew.plist"
mkdir -p "$SUPPORT" "$HOME/Library/LaunchAgents"
cp "$DIR/renew-device-signing.sh" "$SUPPORT/"
chmod +x "$SUPPORT/renew-device-signing.sh"
cp "$DIR/com.doquan.bamgio.renew.plist" "$AGENT"
launchctl bootout "gui/$(id -u)/com.doquan.bamgio.renew" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$AGENT"
echo "Đã cài. Log: ~/Library/Logs/BamGio/renew.log"
