#!/usr/bin/env bash
# ============================================================================
# setup.sh — đưa repo vào /Users/doquan/Desktop/Personal/Application và khởi tạo git
#
# Cách dùng: giải nén file zip, cd vào thư mục vừa giải nén, rồi:
#     bash setup.sh
#
# Script này KHÔNG deploy và KHÔNG tạo repo GitHub. Nó chỉ dựng thư mục + git
# local. Các bước còn lại làm trong Claude Code (xem CLAUDE.md).
# ============================================================================
set -euo pipefail

DEST="/Users/doquan/Desktop/Personal/Application/bam-gio-tap-luyen"
SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "→ Nguồn: $SRC"
echo "→ Đích:  $DEST"
echo

if [ -e "$DEST" ]; then
  echo "✖ $DEST đã tồn tại. Xoá hoặc đổi tên trước rồi chạy lại."
  exit 1
fi

mkdir -p "$(dirname "$DEST")"
mkdir -p "$DEST"

# copy mọi thứ trừ chính script này
/usr/bin/rsync -a --exclude 'setup.sh' --exclude '.git' "$SRC"/ "$DEST"/
echo "✓ Đã copy file"

cd "$DEST"

# kiểm tra công cụ
command -v node >/dev/null || { echo "✖ Chưa có Node. Cài bằng: brew install node"; exit 1; }
echo "✓ Node $(node -v)"

# đóng dấu version cache lần đầu
node scripts/stamp-sw.mjs

git init -q
git add -A
git commit -q -m "Khởi tạo: PWA bấm giờ tập luyện

- App HTML/CSS/JS thuần trong public/index.html, không dependency runtime
- Giữ màn hình sáng 2 lớp: Screen Wake Lock API + video muted dự phòng
- Service worker cache-first, chạy offline
- scripts/stamp-sw.mjs đóng dấu version cache theo hash nội dung"
echo "✓ Đã tạo git repo và commit đầu tiên"

echo
echo "──────────────────────────────────────────────────────────────"
echo "Xong. Tiếp theo:"
echo
echo "  cd $DEST"
echo "  claude"
echo
echo "Rồi dán prompt trong PROMPT-CLAUDE-CODE.md vào Claude Code."
echo "──────────────────────────────────────────────────────────────"
