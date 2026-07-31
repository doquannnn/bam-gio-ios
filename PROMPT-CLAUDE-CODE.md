# Prompt dán vào Claude Code

> **ĐÃ LỖI THỜI — giữ lại chỉ để tham khảo lịch sử.** File này mô tả cách dựng ban đầu
> bằng Netlify CLI thủ công và dặn "đừng bật auto-deploy". Repo giờ đã nối continuous
> deployment với GitHub qua nhánh `release`. Quy trình đúng nằm ở mục "Quy trình
> deploy" trong `CLAUDE.md` — đọc file đó, đừng làm theo file này.

Chạy `claude` trong `/Users/doquan/Desktop/Personal/Application/bam-gio-tap-luyen`
rồi dán từng khối dưới đây. Chia làm 3 việc riêng để dễ kiểm soát.

---

## 1. Nối repo với Netlify (chưa deploy gì)

```
Đọc CLAUDE.md trước. Tôi đã có một site Netlify tạo bằng Netlify Drop, tên
benevolent-kangaroo-c47538. Việc cần làm:

1. Kiểm tra netlify-cli đã cài chưa, chưa thì cài global.
2. netlify login nếu chưa đăng nhập, rồi netlify status để xác nhận.
3. netlify link để nối thư mục này với site benevolent-kangaroo-c47538 đang có.
   Tuyệt đối không tạo site mới — tôi muốn giữ nguyên URL cũ vì đã cài icon
   trên iPhone rồi.
4. Xác nhận netlify.toml được nhận đúng: publish = public, command = node
   scripts/stamp-sw.mjs.

Không chạy deploy ở bước này. Xong thì báo lại site ID và URL.
```

---

## 2. Đẩy lên GitHub (private)

```
Tạo repo GitHub private tên bam-gio-tap-luyen rồi push nhánh main lên.

Dùng gh CLI nếu có; chưa cài thì hướng dẫn tôi cài chứ đừng tự đổi cách khác.
Đừng bật GitHub Actions hay bất kỳ auto-deploy nào — repo này chỉ dùng để lưu
lịch sử, deploy làm thủ công qua Netlify CLI. Lý do ở mục "Quy trình deploy"
trong CLAUDE.md.
```

---

## 3. Deploy nháp để kiểm tra (miễn phí)

```
Chạy npm run preview để tạo một deploy nháp, rồi đưa tôi URL nháp.

Đừng chạy npm run deploy hay netlify deploy --prod. Tôi sẽ tự nói khi nào muốn
lên production.
```

---

## Về sau, khi muốn sửa app

Chỉ cần nói yêu cầu bình thường, ví dụ:

```
Thêm chế độ đếm lên (stopwatch) song song với đếm ngược, để tôi bấm giờ
những buổi tập không cố định số hiệp.
```

Claude Code đã có `CLAUDE.md` nên sẽ biết: sửa trong `public/index.html`, không thêm
dependency, không tự deploy production, và chạy `npm run preview` nếu cần xem thử.

Khi thật sự muốn lên production thì nói rõ:

```
Deploy lên production đi.
```
