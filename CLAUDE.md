# CLAUDE.md

Hướng dẫn tương thích cho Claude Code khi làm việc trong repo này.

## Codex và Claude Code

- `AGENTS.md` là bản hướng dẫn chính. `CLAUDE.md` là bản tương thích
  cho Claude Code.
- Khi thay đổi quy ước chung, cập nhật cả hai file trong cùng commit;
  chỉ khác tên agent hoặc cú pháp đặc thù.
- Cấu hình Codex nằm trong `.codex/`; cấu hình Claude Code nằm trong
  `.claude/`. Xem `agent-settings.md` trước khi đổi một trong hai bên.
- Không thêm skill/agent/rule chỉ để dự phòng. Chỉ tách workflow thành
  skill khi nó lặp lại và có đầu vào/đầu ra rõ ràng.

## Project là gì

PWA bấm giờ tập luyện cá nhân (badminton / pickleball / gym), tiếng Việt, dùng trên
iPhone qua icon home screen. Cấu trúc buổi tập lồng nhau:
`chuẩn bị → rep { hiệp → nghỉ hiệp … } → nghỉ rep → rep tiếp theo`.

Deploy trên Netlify. URL production: `benevolent-kangaroo-c47538.netlify.app`
(cập nhật lại dòng này nếu đổi tên site hoặc gắn custom domain).

## Cấu trúc

```
src/                      ← SỬA Ở ĐÂY, luôn luôn
  index.html              ← khung trang; 2 mốc /* @inject:styles */ và /* @inject:script */
  styles.css
  js/
    app.js                ← điểm vào, nối store + engine + audio + wake + views
    engine.js             ← máy trạng thái bộ đếm — thuần, không DOM, đồng hồ tiêm vào
    schedule.js           ← dựng danh sách pha từ cài đặt — thuần
    format.js             ← định dạng thời gian — thuần
    store.js              ← state cài đặt + phát sự kiện
    prefs.js              ← đọc/ghi localStorage (kho lưu tiêm vào)
    wake.js               ← giữ màn hình sáng: 2 lớp + watchdog
    wake-video.js         ← ⚠️ do máy sinh, xem scripts/make-wake-video.mjs
    audio.js theme.js icons.js dom.js
    views/                ← chỉ vẽ; không giữ state buổi tập
public/                   ← ⚠️ THƯ MỤC DEPLOY, index.html DO MÁY SINH RA
  index.html              ← đừng sửa tay, build sẽ ghi đè
  sw.js manifest.webmanifest icon-*.png favicon-32.png
scripts/
  build.mjs               ← gộp src/ → public/index.html (bộ gộp module tự viết)
  dev.mjs                 ← build + theo dõi src/ + phục vụ localhost:8080
  stamp-sw.mjs            ← đóng dấu version cache vào sw.js
  make-wake-video.mjs     ← sinh lại video mồi giữ màn hình sáng
  make-icons.py           ← tạo lại bộ icon (cần Pillow)
tests/                    ← node --test
ios/                      ← app native (SwiftUI) — KHÔNG ảnh hưởng PWA
  BamGioCore/             ← logic thuần đã port sang Swift, xem ios/README.md
netlify.toml
```

## Ràng buộc cứng — đừng vi phạm

1. **Không thêm dependency runtime.** Không React, không Tailwind, không CDN. File
   deploy phải tự chứa hoàn toàn: mở `public/index.html` bằng `file://` trên máy
   trống là chạy được. Đây là quyết định có chủ đích — app phải hoạt động offline
   trong phòng gym.
2. **Không thêm dependency build.** `scripts/*.mjs` chỉ dùng thư viện chuẩn của
   Node. `npm install` không phải cài gì cả, và Netlify cũng vậy.
3. **`public/index.html` là file do máy sinh ra. Không bao giờ sửa tay.** Sửa trong
   `src/` rồi `npm run build`. Có test canh việc này (`tests/build.test.mjs`) — nó
   sẽ đỏ nếu `public/` lệch với `src/`.
4. **Kết quả build phải là MỘT file duy nhất.** Không tách `public/` thành nhiều
   file JS/CSS. Module hoá nằm ở `src/`, còn bản deploy thì gộp lại.
5. **Không dùng `localStorage` cho state đang chạy của bộ đếm** — chỉ dùng để lưu
   cài đặt (khoá `bamgio.v1`). Thời gian phải tính từ `Date.now()`, xem mục dưới.
6. **Không sửa tay `const CACHE` trong `sw.js`.** `scripts/stamp-sw.mjs` tự ghi
   theo hash nội dung `public/`. Sửa tay là gây lệch.
7. **Thêm/xoá file trong `public/` thì phải cập nhật mảng `ASSETS` trong `sw.js`.**
   `stamp-sw.mjs` sẽ chặn deploy nếu lệch — đó là chủ ý, đừng vô hiệu hoá cái check đó.
8. **Chuỗi hiển thị viết tiếng Việt**, giọng ngắn gọn như hiện tại ("Tập", "Nghỉ giữa
   hiệp", "Cố lên!"). Không đổi sang tiếng Anh.

### Bộ gộp module trong build.mjs

Cố tình bé và ngu. Nó chỉ hiểu đúng tập cú pháp mà `src/` đang dùng:

- `import { a, b as c } from './x.js';` — một dòng, đường dẫn tương đối, đủ đuôi `.js`
- `export const/let/var/function/class Tên …`
- `export { a, b };`

Không có `export default`, không namespace import, không re-export, không import
nhiều dòng. Gặp thứ lạ nó ném lỗi kèm số dòng chứ không đoán bừa. Nếu thật sự cần
cú pháp mới thì sửa `build.mjs` cho hiểu, đừng kéo bundler bên ngoài về.

Import vòng cũng bị chặn — đồ thị module phải là DAG.

## Những chỗ dễ vỡ

### Đếm thời gian
`engine.js` **không** cộng dồn từng tick. Nó lưu `baseMs` (ms đã tích luỹ) +
`startTs` (mốc `now()` lúc chạy) rồi tính lại elapsed mỗi lần `sync()`. Nhờ vậy khi
màn hình tắt hoặc app xuống nền — lúc đó `setInterval` bị hệ điều hành throttle —
quay lại vẫn đúng giờ. **Đừng đổi sang kiểu `elapsed += 100`.**

Có test canh đúng điều này: *"màn hình tắt / app xuống nền: một lần sync vẫn ra đúng
giờ"* trong `tests/engine.test.mjs`.

Đồng hồ được tiêm qua `createEngine({ now })` — nhờ vậy test tua thời gian được.

### Giữ màn hình sáng — 2 lớp CHẠY SONG SONG, đừng bỏ lớp nào
- Lớp A: `navigator.wakeLock.request('screen')` — Safari 16.4+, Chrome 84+, cần HTTPS.
- Lớp B: thẻ `<video>` 1px muted phát ngầm.

**Lỗi cũ đã sửa, đừng làm lại:** bản trước xin được lớp A là `return` luôn, nên lớp B
không bao giờ chạy. Trên PWA iOS wake lock có lúc xin được mà vẫn vô tác dụng, và hệ
thống lặng lẽ thu hồi sentinel khi app xuống nền — không có gì xin lại ⇒ màn hình tắt
giữa pha nghỉ 1 phút. Giờ cả hai lớp cùng bật, cộng thêm:

- **Watchdog** mỗi `WATCHDOG_MS` (4s): lớp nào chết thì dựng lại lớp đó.
- **Lưới tua ngược**: `loop` của thẻ video KHÔNG đáng tin — đo được là clip ngắn phát
  hết một vòng rồi dừng hẳn (`paused = true`, `currentTime = 0`). Nên sắp hết clip là
  tua ngược, video không bao giờ chạm `ended`.
- **Nguồn MP4 dài 1 tiếng** (`make-wake-video.mjs` kéo dài atom thời lượng của clip
  5 khung hình gốc) để trong một buổi tập nó không phải lặp lần nào.
- `enable()` phải phát video **đồng bộ**, trước mọi `await` — hết cử chỉ chạm là iOS
  chặn `play()`.

Nhãn trạng thái ở góc trên phải phản ánh lớp đang hoạt động.

### Âm thanh trên iOS
- `AudioContext` phải được tạo/resume **trong** một cử chỉ chạm của người dùng, nếu
  không iOS chặn. Vì thế `audio.unlock()` được gọi ở mọi nút phát ra tiếng.
- `navigator.audioSession.type` chỉ Safari hỗ trợ; bọc try/catch, đừng bỏ.

**Đánh đổi đã biết, đừng cố "sửa":** iOS không cho vừa trộn tiếng với app khác vừa
bỏ qua công tắc Silent. WebKit ánh xạ `'transient'`/`'ambient'` về category
AmbientSound (trộn được, theo công tắc Silent) và `'playback'` về MediaPlayback
(độc chiếm, bỏ qua công tắc Silent) — Web API không mở ra tổ hợp
Playback + mixWithOthers. Nên đây là lựa chọn của người dùng, không phải hằng số:
công tắc **"Nghe nhạc app khác"** (`mixAudio`, mặc định BẬT) quyết định
`applySession()` đặt `'transient'` hay `'playback'`.

- Gán giá trị lạ vào thuộc tính enum của WebIDL thì bị **bỏ qua im lặng**, không ném
  lỗi. Vì thế `applySession()` đọc lại `type` để kiểm tra, và lùi về `'ambient'` chứ
  không bao giờ lùi về `'playback'` — lùi kiểu đó là cắt nhạc người ta đang nghe.
- `applySession()` gọi được ngoài cử chỉ chạm (chỉ đặt category, không kích hoạt
  session), nên `app.js` gọi ngay lúc mở app: mở app không được cắt nhạc đang phát.
- Video giữ màn hình sáng không phá chuyện này: nó `muted` và bản thân file không có
  audio track nào, nên WebKit xếp nó là media câm và không giành audio session.

### Layout iPhone
Dùng `env(safe-area-inset-*)` và `100dvh`. `apple-mobile-web-app-status-bar-style` là
`black-translucent` nên nội dung tràn lên vùng status bar — padding top bù bằng
`var(--sat)`. Đổi meta này là vỡ layout.

### Vòng tròn đếm giờ và icon bên trong
Chỉ `.ring-box > svg.ring-progress` mới được trải kín khung và `rotate(-90deg)`.
**Đừng viết `.ring-box svg`** — selector con cháu sẽ tóm luôn icon nằm giữa vòng
(cái cúp lúc hoàn thành), phóng to nó kín khung rồi xoay ngang. Lỗi này đã từng xảy
ra; `tests/markup.test.mjs` canh không cho tái diễn.

## Chạy thử tại máy

```bash
npm run dev          # build + theo dõi src/ + http://localhost:8080
```

Service worker cần secure context nên chỉ đăng ký trên `https:` hoặc `localhost`.
Trên `localhost` là đăng ký được, dùng để test offline.

⚠️ Đang sửa mà thấy bản cũ lì lợm thì **gần như chắc chắn là service worker** đang
trả bản đã cache — nó rất dễ làm mất thì giờ debug oan. Cách xử: DevTools →
Application → Service Workers → Unregister (nhớ xoá cả Cache Storage), hoặc mở tab
ẩn danh.

## Chạy test

```bash
npm test             # build lại rồi chạy toàn bộ test
```

Dùng `node --test` có sẵn, không cài thêm gì. Nguyên tắc khi thêm test:

- Logic thuần (`schedule`, `format`, `engine`) test trực tiếp, không cần DOM.
- Thứ chạm vào trình duyệt thì tiêm phụ thuộc vào: `createEngine({ now })`,
  `createPrefs(storage)`, `createWakeSaver({ video, nav, setIntervalFn, now })`,
  `createAudio({ win })`. Đồ giả nằm trong `tests/helpers.mjs`.
- `tests/build.test.mjs` canh kết quả build: không tham chiếu ra mạng, `public/`
  khớp `src/`, mọi `byId()` đều có id thật trong HTML.

## App native trong `ios/`

Đang chuyển dần sang app native cho iPhone. **PWA không bị xoá và không bị sửa** —
`src/`, `public/`, `tests/`, Netlify giữ nguyên toàn bộ, vẫn là bản đang dùng thật
và là đường lui khi profile ký của Apple có vấn đề.

Vì vậy: sửa trong `ios/` thì đừng đụng `src/`, và ngược lại. Hai bên là hai bản
độc lập, không chia sẻ code.

`ios/BamGioCore` là bản port của `engine.js` + `schedule.js` + `format.js` sang
Swift, giữ nguyên mọi ràng buộc gốc (đặc biệt là **không cộng dồn từng tick**).
Nó đã được đối chiếu từng dòng với bản JS. Chi tiết trong `ios/README.md`.

`swift test` cần Xcode đầy đủ — Command Line Tools không kèm `Testing.framework`.

## Quy trình deploy — ĐỌC KỸ, có tốn tiền

Netlify tính theo credit. Gói Free = **300 credit/tháng, hard limit**.
Mỗi **production deploy = 15 credit** ⇒ chỉ **20 lần/tháng**. Bandwidth và request của
app này gộp lại dưới 1 credit/tháng nên deploy là khoản duy nhất đáng lo.

Repo nối continuous deployment với GitHub (`doquannnn/bam-gio-tap-luyen`, private).
**Production branch là `main`, auto publishing đang bật.** Hệ quả phải nhớ:

```
git push origin main   → Netlify build + publish NGAY. TỐN 15 CREDIT.
```

Không có nhánh nào an toàn để push. `main` là nhánh duy nhất, và chạm vào nó là tốn
tiền. 20 lần push là hết quota tháng.

Netlify chạy `npm run build && npm run stamp` trên máy build của nó. Không có
dependency nào để cài, nên bước này không hỏng vì mạng.

**Quy tắc cho Claude Code — quan trọng nhất file này:**
- **KHÔNG BAO GIỜ tự chạy `git push`** khi chưa được yêu cầu rõ ràng bằng lời.
  Không có ngoại lệ "sửa nhỏ nên push luôn cho tiện". Mỗi push là 15 credit.
- Sửa code xong thì **commit vào nhánh hiện tại ở local rồi dừng lại**,
  báo nhánh và commit để người dùng duyệt. Commit không tốn gì; chỉ
  push `main` mới kích hoạt production deploy.
- Trước khi commit: chạy `npm test` (đã bao gồm build) rồi `npm run stamp`, và
  commit luôn `public/index.html` + `public/sw.js` đã cập nhật.
- Gom nhiều commit rồi push một lần. Người dùng nói "deploy đi" / "push đi" thì mới
  push, và push là publish luôn — không có bước nháp nào chặn ở giữa.
- Deploy thất bại không tốn credit, nên cứ để `stamp-sw.mjs` chặn khi phát hiện lệch.

Deploy Previews và Branch deploys phải **tắt** trong Netlify UI. Bật lên là mỗi nhánh
phụ / mỗi PR đều sinh deploy riêng và ăn thêm credit ngoài dự tính.

### Bẫy: "unrecognized Git contributor" — build bị chặn im lặng

Repo này là **private**, và gói Free chỉ cho build commit của **tài khoản Git đã
liên kết** với team Netlify. Commit mang identity lạ ⇒ Netlify **chặn build và
KHÔNG báo status nào về GitHub**: không commit status, không deployments, không
check-run. Nhìn từ phía git thì y hệt như Netlify chết — rất dễ đi lạc hướng.

Đã dính một lần rồi. Triệu chứng nhận dạng:

- `git push` thành công, commit có trên GitHub
- `gh api repos/.../commits/main/status` trả `pending` với mảng statuses rỗng
- production vẫn nội dung cũ sau nhiều phút
- lý do thật chỉ hiện ở **Netlify → Deploys**, dòng đỏ "Build blocked: This commit
  is from an unrecognized Git contributor"

Cách xử: Netlify → **Members → Git Contributors** → nối tài khoản GitHub
(`doquannnn`). Sau đó **Trigger deploy** lại, không cần push lại.

Muốn tránh hẳn thì giữ `git config user.email` khớp email đã verify trên GitHub của
tài khoản đang liên kết. Kiểm tra nhanh trước khi push từ máy lạ:

```bash
git log -1 --pretty='%an <%ae>'
```

## Sau khi deploy, cập nhật trên iPhone

Version cache đổi ⇒ service worker mới được cài. Mở app **2 lần**: lần đầu tải bản mới
về nền, lần sau mới thấy. Không cần xoá và cài lại icon.
