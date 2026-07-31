/* ============================================================================
   Service worker — cho phép app chạy offline.

   KHÔNG sửa tay dòng CACHE bên dưới. `scripts/stamp-sw.mjs` tự đóng dấu lại
   theo hash nội dung của public/ mỗi lần deploy, nên version luôn khớp code.
   ========================================================================== */
const CACHE = 'bamgio-a81a8f5497';

const ASSETS = [
  './',
  './index.html',
  './manifest.webmanifest',
  './icon-180.png',
  './icon-192.png',
  './icon-512.png',
  './icon-maskable-512.png',
  './favicon-32.png',
];

self.addEventListener('install', e => {
  e.waitUntil(
    caches.open(CACHE)
      // `cache: 'reload'` là BẮT BUỘC. Không có nó, addAll() đi qua HTTP cache của
      // trình duyệt và service worker mới sẽ precache lại đúng file cũ — version
      // cache đổi nhưng nội dung không đổi, cực khó lần ra.
      .then(c => c.addAll(ASSETS.map(u => new Request(u, { cache: 'reload' }))))
      .then(() => self.skipWaiting())
  );
});

self.addEventListener('activate', e => {
  e.waitUntil(
    caches.keys()
      .then(keys => Promise.all(keys.filter(k => k !== CACHE).map(k => caches.delete(k))))
      .then(() => self.clients.claim())
  );
});

self.addEventListener('fetch', e => {
  const req = e.request;
  if (req.method !== 'GET') return;

  // Điều hướng trang → luôn trả index.html trong cache
  if (req.mode === 'navigate') {
    e.respondWith(
      caches.match('./index.html').then(hit => hit || fetch(req))
    );
    return;
  }

  // Tài nguyên khác → cache trước, không gọi mạng nếu đã có
  e.respondWith(
    caches.match(req, { ignoreSearch: true }).then(hit => {
      if (hit) return hit;
      return fetch(req).then(res => {
        if (res && res.ok && res.type === 'basic') {
          const copy = res.clone();
          caches.open(CACHE).then(c => c.put(req, copy));
        }
        return res;
      });
    })
  );
});
