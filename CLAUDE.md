# CLAUDE.md

Hướng dẫn cho Claude Code khi làm việc trong repo này.

## Project là gì

PWA bấm giờ tập luyện cá nhân (badminton / pickleball / gym), tiếng Việt, dùng trên
iPhone qua icon home screen. Cấu trúc buổi tập lồng nhau:
`chuẩn bị → rep { hiệp → nghỉ hiệp … } → nghỉ rep → rep tiếp theo`.

Deploy trên Netlify. URL production: `benevolent-kangaroo-c47538.netlify.app`
(cập nhật lại dòng này nếu đổi tên site hoặc gắn custom domain).

## Cấu trúc

```
public/                   ← thư mục được deploy, KHÔNG có gì ngoài file chạy thật
  index.html              ← TOÀN BỘ app: HTML + CSS + JS trong 1 file
  sw.js                   ← service worker (offline)
  manifest.webmanifest
  icon-*.png favicon-32.png
scripts/
  stamp-sw.mjs            ← đóng dấu version cache, chạy tự động khi deploy
  make-icons.py           ← tạo lại bộ icon (cần Pillow)
netlify.toml              ← publish dir, build command, header cache
```

## Ràng buộc cứng — đừng vi phạm

1. **Không thêm dependency runtime.** Không React, không Tailwind, không CDN, không
   bundler. App phải chạy được khi mở `public/index.html` trên máy trống. Đây là
   quyết định có chủ đích: app phải hoạt động offline trong phòng gym.
2. **Không tách `index.html` thành nhiều file.** Một file là cố ý, để giảm số request
   và giữ mọi thứ trong tầm mắt.
3. **Không dùng `localStorage` cho state đang chạy của bộ đếm** — chỉ dùng để lưu cài
   đặt (khoá `bamgio.v1`). Thời gian phải tính từ `Date.now()`, xem mục dưới.
4. **Không sửa tay `const CACHE` trong `sw.js`.** `scripts/stamp-sw.mjs` tự ghi theo
   hash nội dung `public/`. Sửa tay là gây lệch.
5. **Thêm/xoá file trong `public/` thì phải cập nhật mảng `ASSETS` trong `sw.js`.**
   `stamp-sw.mjs` sẽ chặn deploy nếu lệch — đó là chủ ý, đừng vô hiệu hoá cái check đó.
6. **Chuỗi hiển thị viết tiếng Việt**, giọng ngắn gọn như hiện tại ("Tập", "Nghỉ giữa
   hiệp", "Cố lên!"). Không đổi sang tiếng Anh.

## Những chỗ dễ vỡ

### Đếm thời gian
Bộ đếm **không** cộng dồn từng tick. Nó lưu `S.base` (ms đã tích luỹ) + `S.startTs`
(mốc `Date.now()` lúc chạy) rồi tính lại `elapsed` mỗi lần vẽ. Nhờ vậy khi màn hình
tắt hoặc app xuống nền — lúc đó `setInterval` bị hệ điều hành throttle — quay lại vẫn
đúng giờ. **Đừng đổi sang kiểu `elapsed += 100`.**

### Giữ màn hình sáng — 2 lớp, đừng bỏ lớp nào
- Lớp A: `navigator.wakeLock.request('screen')` — Safari 16.4+, Chrome 84+, cần HTTPS.
- Lớp B: thẻ `<video>` 1px muted loop (`TINY_MP4` / `TINY_WEBM` nhúng base64) — đỡ
  trường hợp lớp A bị chặn, gồm cả bug WebKit ở PWA iOS 16.4–18.3.

Lớp A phải xin lại khi `visibilitychange` và `pageshow`, vì hệ thống thu hồi wake lock
khi app xuống nền. Nhãn trạng thái ở góc trên phải phản ánh lớp đang hoạt động.

### Âm thanh trên iOS
- `AudioContext` phải được tạo/resume **trong** một cử chỉ chạm của người dùng, nếu
  không iOS chặn. Vì thế `ensureAudio()` được gọi trong `startSession`, `resume`, v.v.
- `navigator.audioSession.type = 'playback'` để beep vẫn kêu khi iPhone bật công tắc
  Silent. Chỉ Safari hỗ trợ; bọc try/catch, đừng bỏ.

### Layout iPhone
Dùng `env(safe-area-inset-*)` và `100dvh`. `apple-mobile-web-app-status-bar-style` là
`black-translucent` nên nội dung tràn lên vùng status bar — padding top bù bằng
`var(--sat)`. Đổi meta này là vỡ layout.

## Chạy thử tại máy

```bash
npm run dev          # http://localhost:8080
```

Service worker cần secure context nên chỉ đăng ký trên `https:` hoặc `localhost`.
Trên `localhost` là đăng ký được, dùng để test offline.

Đang sửa mà bị cache cũ chặn: DevTools → Application → Service Workers → Unregister,
hoặc mở tab Private.

## Quy trình deploy — ĐỌC KỸ, có tốn tiền

Netlify tính theo credit. Gói Free = **300 credit/tháng, hard limit**.
Mỗi **production deploy = 15 credit** ⇒ chỉ **20 lần/tháng**. Bandwidth và request của
app này gộp lại dưới 1 credit/tháng nên deploy là khoản duy nhất đáng lo.

Repo nối continuous deployment với GitHub (`doquannnn/bam-gio-tap-luyen`, private),
nhưng **production branch là `release`, KHÔNG phải `main`**. Đây là điểm mấu chốt:

```
git push origin main          → KHÔNG deploy, không tốn credit. Push bao nhiêu cũng được.
git push origin main:release  → Netlify build + publish. TỐN 15 CREDIT.
```

Netlify chạy `node scripts/stamp-sw.mjs` trên máy build của nó, nên máy cá nhân
không cần cài Node để publish.

**Quy tắc cho Claude Code:**
- **Không bao giờ tự chạy `git push origin main:release`** (hay bất kỳ lệnh nào đẩy
  vào `release`) khi chưa được yêu cầu rõ ràng. Sửa code xong thì commit vào `main`,
  báo lại và chờ.
- Push vào `main` thì tự do — nhánh đó không kích hoạt deploy.
- Gom nhiều thay đổi vào một lần đẩy `release`. Đừng publish từng sửa nhỏ.
- Deploy thất bại không tốn credit, nên cứ để `stamp-sw.mjs` chặn khi phát hiện lệch.

Deploy Previews và Branch deploys phải **tắt** trong Netlify UI. Bật lên là mỗi nhánh
phụ / mỗi PR đều sinh deploy riêng và ăn thêm credit ngoài dự tính.

Vẫn còn đường thủ công qua CLI nếu cần (`npm run preview` / `npm run deploy`), nhưng
cách này đòi Node + `netlify` CLI trên máy. Mặc định dùng đường `release` ở trên.

## Sau khi deploy, cập nhật trên iPhone

Version cache đổi ⇒ service worker mới được cài. Mở app **2 lần**: lần đầu tải bản mới
về nền, lần sau mới thấy. Không cần xoá và cài lại icon.
