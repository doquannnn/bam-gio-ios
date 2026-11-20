#!/bin/zsh
# Hook Claude Code (SessionStart + UserPromptSubmit): báo kết quả gia hạn chữ ký
# mới trong ~/Library/Logs/BamGio/renew.log (thành công hoặc lỗi) vào phiên Claude.
# Mỗi kết quả chỉ báo một lần: vị trí dòng đã báo lưu trong STATE.
set -u

LOG="$HOME/Library/Logs/BamGio/renew.log"
SUPPORT="$HOME/Library/Application Support/BamGio"
STATE="$SUPPORT/claude-hook-offset"
EXPIRY="$SUPPORT/installed-expiry"

event=$(/usr/bin/jq -r '.hook_event_name // "UserPromptSubmit"' 2>/dev/null)
[[ -n "$event" ]] || event=UserPromptSubmit
[[ -f "$LOG" ]] || exit 0

total=$(/usr/bin/wc -l < "$LOG" | tr -d ' ')
if [[ -f "$STATE" ]]; then
  offset=$(cat "$STATE" 2>/dev/null)
  [[ "$offset" == <-> ]] || offset=0
  (( offset > total )) && offset=0   # log bị xoá/làm mới
  first_run=0
else
  offset=0
  first_run=1
fi
print -r -- "$total" > "$STATE"
(( total > offset )) || exit 0

results=$(/usr/bin/tail -n +$(( offset + 1 )) "$LOG" | /usr/bin/grep -E '^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9:]{8} (Đã cài|Lỗi:)')
[[ -n "$results" ]] || exit 0
# Lần đầu chạy hook: chỉ báo kết quả gần nhất, không dội cả lịch sử.
(( first_run )) && results=$(print -r -- "$results" | /usr/bin/tail -n 1)

ok=$(print -r -- "$results" | /usr/bin/grep -c ' Đã cài')
fail=$(print -r -- "$results" | /usr/bin/grep -c ' Lỗi:')
last=$(print -r -- "$results" | /usr/bin/tail -n 1)

lines=()
if (( ok > 0 )); then
  lines+=("✅ Gia hạn chữ ký Bấm Giờ thành công: $(print -r -- "$results" | /usr/bin/grep ' Đã cài' | /usr/bin/tail -n 1)")
fi
if (( fail > 0 )); then
  last_fail=$(print -r -- "$results" | /usr/bin/grep ' Lỗi:' | /usr/bin/tail -n 1)
  lines+=("❌ Gia hạn chữ ký Bấm Giờ thất bại ${fail} lần, lần cuối: ${last_fail}")
fi
if (( ok > 0 && fail > 0 )); then
  [[ "$last" == *" Lỗi:"* ]] && lines+=("Kết quả mới nhất: LỖI.") || lines+=("Kết quả mới nhất: thành công.")
fi
if [[ -f "$EXPIRY" ]]; then
  exp=$(cat "$EXPIRY" 2>/dev/null)
  [[ "$exp" == <-> ]] && lines+=("Bản đang cài hết hạn: $(/bin/date -r "$exp" '+%d/%m %H:%M').")
fi

msg=$(print -rl -- "${lines[@]}")
/usr/bin/jq -n --arg m "$msg" --arg e "$event" \
  '{systemMessage: $m, hookSpecificOutput: {hookEventName: $e, additionalContext: ("Thông báo tự động từ hook gia hạn chữ ký BamGio (renew.log):\n" + $m)}}'
