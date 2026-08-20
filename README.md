# Bấm giờ tập luyện

PWA bấm giờ tập theo **rep · hiệp · nghỉ**, giữ màn hình luôn sáng, chạy offline,
đặt icon trên home screen iPhone.

Buổi tập chạy tiếp khi ta rời màn hình đếm giờ và hiện lên thành thẻ **Live
Activity** ở đầu màn hình cài đặt; xoay ngang thì đổi sang khung kiểu **StandBy**
đọc được từ cuối phòng; bật công tắc là đưa được cả ra **màn hình khoá**.

Không dependency runtime, không framework. Source chia module ES trong `src/`,
build gộp lại thành đúng một file `public/index.html` tự chứa.

## Cấu trúc

```
src/                  ← SỬA Ở ĐÂY
  index.html          ← khung trang, có 2 mốc @inject
  styles.css
  js/
    app.js            ← điểm vào, nối mọi thứ lại
    engine.js         ← máy trạng thái bộ đếm (thuần, đồng hồ tiêm vào)
    schedule.js       ← dựng danh sách pha từ cài đặt (thuần)
    activity.js       ← Live Activity: snapshot → các khung hiển thị (thuần)
    live.js           ← đưa buổi tập ra màn hình khoá (Media Session)
    store.js  prefs.js ← cài đặt người dùng + lưu xuống localStorage
    wake.js           ← giữ màn hình sáng, 2 lớp + watchdog
    audio.js          ← tiếng bíp bằng Web Audio
    format.js  theme.js  icons.js  dom.js
    views/            ← chỉ vẽ, không giữ state buổi tập
public/               ← THƯ MỤC DEPLOY, do máy sinh ra, đừng sửa tay
scripts/
  build.mjs           ← gộp src/ → public/index.html
  dev.mjs             ← build + theo dõi + phục vụ localhost:8080
  stamp-sw.mjs        ← đóng dấu version cache vào sw.js
  make-wake-video.mjs ← sinh lại video mồi giữ màn hình sáng
tests/                ← node --test, không cần cài gì
```

## Chạy tại máy

```bash
npm run dev
```

Mở http://localhost:8080. Sửa gì trong `src/` là tự build lại, F5 là thấy.

## Chạy test

```bash
npm test
```

Build lại rồi chạy toàn bộ test bằng `node --test` (có sẵn trong Node, không cài
thêm gì). Test phủ: dựng lịch tập, máy trạng thái bộ đếm, lưu cài đặt, âm thanh,
lớp giữ màn hình sáng, thẻ Live Activity, cầu nối màn hình khoá, và cả kết quả build.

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

Netlify tự chạy `npm run build && npm run stamp` trên máy build của nó.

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
