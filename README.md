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

Netlify theo dõi nhánh `main` của repo GitHub `doquannnn/bam-gio-tap-luyen`,
auto publishing bật sẵn.

```bash
git commit           # miễn phí, commit bao nhiêu cũng được
git push origin main # publish lên production NGAY — tốn 15 Netlify credit
```

Gói Free có 300 credit/tháng ⇒ **tối đa 20 lần push/tháng**. Gom nhiều commit lại rồi
push một lần; đừng push từng sửa lặt vặt.

Muốn xem thử trước khi tốn credit thì chạy local (`npm run dev`) chứ đừng push để thử.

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
