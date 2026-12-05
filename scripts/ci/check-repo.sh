#!/usr/bin/env bash
# Kiểm tra tĩnh cho repo iOS, chạy được trên Linux lẫn macOS (không cần Xcode).
# Dùng trong CI (job "checks") và chạy tay: bash scripts/ci/check-repo.sh
set -euo pipefail
cd "$(dirname "$0")/../.."

fail=0
section_fail=0
err() { echo "error: $*" >&2; fail=1; section_fail=1; }
# In kết quả từng mục rồi đặt lại cờ lỗi của mục.
ok() { if [ "$section_fail" = 0 ]; then echo "ok: $*"; else echo "FAIL: $*"; fi; section_fail=0; }

# 1. Mọi plist/entitlements phải parse được (Xcode báo lỗi khó hiểu nếu hỏng).
while IFS= read -r f; do
  python3 -c 'import plistlib,sys; plistlib.load(open(sys.argv[1],"rb"))' "$f" \
    || err "plist hỏng: $f"
done < <(git ls-files '*.plist' '*.entitlements')
ok "plist/entitlements"

# 2. Scheme dùng chung phải là XML hợp lệ.
while IFS= read -r f; do
  python3 -c 'import sys,xml.dom.minidom as m; m.parse(sys.argv[1])' "$f" \
    || err "scheme hỏng: $f"
done < <(git ls-files '*.xcscheme')
ok "xcscheme"

# 3. File .swift trong project và trên đĩa phải khớp: file bị xoá mà project còn
#    trỏ tới làm build hỏng; file mới quên thêm vào project thì không được biên dịch.
pbx=BamGio.xcodeproj/project.pbxproj
referenced=$(grep -oE 'path = [^;"]*\.swift;' "$pbx" | sed -E 's/^path = //; s/;$//' | sort -u)
on_disk=$(git ls-files 'BamGio/*.swift' 'BamGioActivity/*.swift' 'BamGioUITests/*.swift' 'Shared/*.swift' | sort -u)
missing=$(comm -23 <(echo "$referenced") <(echo "$on_disk"))
unreferenced=$(comm -13 <(echo "$referenced") <(echo "$on_disk"))
[ -z "$missing" ] || err "project.pbxproj trỏ tới file không có trong repo: $missing"
[ -z "$unreferenced" ] || err "file .swift chưa thêm vào project.pbxproj: $unreferenced"
ok "project.pbxproj khớp file .swift"

# 4. Cú pháp script shell (zsh nếu có, ví dụ trên macOS runner).
while IFS= read -r f; do
  shebang=$(head -1 "$f")
  case "$shebang" in
    *zsh*) if command -v zsh >/dev/null; then zsh -n "$f" || err "lỗi cú pháp: $f"
           else echo "skip: chưa có zsh để kiểm $f"; fi ;;
    *)     bash -n "$f" || err "lỗi cú pháp: $f" ;;
  esac
done < <(git ls-files '*.sh')
ok "cú pháp script"

# 5. Không commit chứng chỉ, profile hoặc khoá ký.
secrets=$(git ls-files | grep -iE '\.(p12|mobileprovision|provisionprofile|cer|pem|key|p8)$' || true)
[ -z "$secrets" ] || err "file ký/khoá không được commit: $secrets"
ok "không có file ký/khoá"

exit $fail
