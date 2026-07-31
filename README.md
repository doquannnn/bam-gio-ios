# Bấm giờ tập luyện

PWA bấm giờ tập theo **rep · hiệp · nghỉ**, giữ màn hình luôn sáng, chạy offline,
đặt icon trên home screen iPhone.

App là HTML/CSS/JS thuần trong một file duy nhất `public/index.html`. Không bundler,
không dependency runtime.

## Chạy tại máy

```bash
npm run dev          # http://localhost:8080
```

## Deploy

Netlify theo dõi nhánh `release` của repo GitHub `doquannnn/bam-gio-tap-luyen`.
Nhánh `main` **không** kích hoạt deploy.

```bash
git push origin main             # lưu code — miễn phí, push thoải mái
git push origin main:release     # publish lên production — tốn 15 Netlify credit
```

Gói Free có 300 credit/tháng ⇒ **tối đa 20 lần publish/tháng**. Gom thay đổi lại rồi
đẩy `release` một lần.

Đường thủ công qua CLI vẫn dùng được nếu muốn deploy nháp, nhưng cần Node trên máy:

```bash
npm i -g netlify-cli && netlify login && netlify link
npm run preview      # URL nháp để kiểm tra
```

## Cài lên iPhone

Mở URL bằng **Safari** → Share → **Add to Home Screen**.
Trên Mac: Safari → *File → Add to Dock*.

## Cập nhật

`scripts/stamp-sw.mjs` tự đóng dấu version cache theo hash nội dung `public/`, chạy
tự động khi deploy. Sau khi deploy, mở app trên iPhone 2 lần để nhận bản mới.

## Tạo lại icon

```bash
pip install Pillow
npm run icons
```

Chi tiết ràng buộc kỹ thuật và những chỗ dễ vỡ: xem `CLAUDE.md`.
