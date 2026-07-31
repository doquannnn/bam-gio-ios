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

```bash
npm run preview      # URL nháp để kiểm tra — miễn phí
npm run deploy       # lên production — tốn 15 Netlify credit
```

Lần đầu cần cài CLI và liên kết với site đang có:

```bash
npm i -g netlify-cli
netlify login
netlify link         # chọn site benevolent-kangaroo-c47538
```

Gói Free có 300 credit/tháng ⇒ **tối đa 20 lần deploy production/tháng**. Gom thay đổi
lại rồi deploy một lần.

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
