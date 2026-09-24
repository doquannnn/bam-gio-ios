# Ánh xạ Claude Code ↔ Codex

Repo dùng Codex làm agent chính nhưng vẫn giữ Claude Code hoạt động được.
Cập nhật theo **ý nghĩa**, không sao chép nguyên cú pháp giữa hai hệ.

| Claude Code | Codex | Quy ước |
|---|---|---|
| `CLAUDE.md` | `AGENTS.md` | `AGENTS.md` là bản chính; giữ nội dung chung đồng bộ |
| `.claude/launch.json` | Local Environment/Action trong Codex Desktop | Action phát triển chạy `npm run dev`; cấu hình qua UI để Codex sinh file đúng schema |
| Cài đặt/quyền project của Claude | `.codex/config.toml` và `.codex/rules/*.rules` | Chỉ thêm rule khi có quyền Claude thật sự cần ánh xạ |
| `.claude/skills/<name>/` | `.agents/skills/<name>/` | Chỉ tạo skill cho workflow lặp lại; đồng bộ instructions và tài nguyên |

## Thiết lập Codex hiện tại

- `.codex/config.toml` dùng `on-request` + `workspace-write` và tắt network cho
  lệnh chạy trong sandbox.
- Không ghim model, reasoning effort hay personality ở cấp repo.
- Không có `.codex/rules/` vì repo chưa có danh sách quyền lệnh Claude
  tương ứng. Không nên tự cho phép command rộng chỉ để giảm prompt.
- Sau khi checkout lần đầu, trust project và khởi động lại Codex để nạp
  `AGENTS.md` và `.codex/config.toml`.

## Local Environment trong Codex Desktop

Repo không có dependency npm cần cài, nên không cần setup script. Trong
Codex Desktop, tạo action `Dev` với lệnh:

```bash
npm run dev
```

Codex sẽ lưu Local Environment trong `.codex/`; commit file do app sinh ra nếu
muốn chia sẻ action cho các checkout khác. Không tự đoán schema từ
`.claude/launch.json`.

## Khi thay đổi cấu hình agent

1. Cập nhật bản tương ứng của agent còn lại trong cùng commit.
2. Nếu không có tương đương 1:1, ghi rõ khác biệt và ranh giới ở file này.
3. Không lưu secret, token, cấu hình cá nhân hoặc trust state vào repo.
4. Kiểm tra `git diff --check`; nếu có rules thì kiểm tra thêm bằng
   `codex execpolicy check`.

Tài liệu: [AGENTS.md](https://learn.chatgpt.com/docs/agent-configuration/agents-md),
[Config basics](https://learn.chatgpt.com/docs/config-file/config-basic),
[Local environments](https://learn.chatgpt.com/docs/environments/local-environment).
