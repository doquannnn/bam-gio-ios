#!/usr/bin/env node
/**
 * Máy chủ dev: build một lần, theo dõi src/ để build lại, rồi phục vụ public/.
 *
 * Zero dependency, đúng tinh thần dự án. Không có live-reload — cứ F5 là thấy
 * bản mới, vì build lại xong trước khi trình duyệt kịp hỏi.
 *
 *     npm run dev     →  http://localhost:8080
 *
 * localhost là secure context nên service worker VẪN đăng ký ở đây. Đang sửa mà
 * thấy bản cũ lì lợm: DevTools → Application → Service Workers → Unregister,
 * hoặc mở tab ẩn danh.
 */

import { createServer } from 'node:http';
import { watch } from 'node:fs';
import { readFile } from 'node:fs/promises';
import { extname, join, normalize, resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

import { build } from './build.mjs';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const PUBLIC = resolve(ROOT, 'public');
const SRC = resolve(ROOT, 'src');
const PORT = Number(process.env.PORT) || 8080;

const MIME = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.webmanifest': 'application/manifest+json; charset=utf-8',
  '.png': 'image/png',
  '.svg': 'image/svg+xml',
  '.ico': 'image/x-icon',
};

/* --------------------------- build lại khi sửa --------------------------- */

let building = null;
let pending = false;

async function rebuild(reason) {
  if (building) {
    pending = true;
    return building;
  }
  building = (async () => {
    try {
      const r = await build();
      console.log(`  ↻ build lại (${reason}) — ${r.modules} module, ${(r.bytes / 1024).toFixed(1)} kB`);
    } catch (err) {
      console.error(`  ✖ ${err.message || err}`);
    } finally {
      building = null;
      if (pending) {
        pending = false;
        rebuild('có thay đổi tiếp');
      }
    }
  })();
  return building;
}

/** fs.watch bắn nhiều sự kiện cho một lần lưu file — gom lại rồi mới build. */
function watchSource() {
  let timer = null;
  watch(SRC, { recursive: true }, (_event, filename) => {
    if (!filename) return;
    clearTimeout(timer);
    timer = setTimeout(() => rebuild(String(filename)), 60);
  });
}

/* --------------------------------- server -------------------------------- */

const server = createServer(async (req, res) => {
  const url = new URL(req.url || '/', `http://${req.headers.host}`);
  let pathname = decodeURIComponent(url.pathname);
  if (pathname.endsWith('/')) pathname += 'index.html';

  // Chặn leo thư mục: mọi đường dẫn phải nằm trong public/.
  const filePath = join(PUBLIC, normalize(pathname).replace(/^(\.\.[/\\])+/, ''));
  if (!filePath.startsWith(PUBLIC)) {
    res.writeHead(403).end('Cấm');
    return;
  }

  await building; // đang build dở thì chờ, tránh phục vụ file nửa vời

  try {
    const body = await readFile(filePath);
    res.writeHead(200, {
      'Content-Type': MIME[extname(filePath)] || 'application/octet-stream',
      // Dev thì không cache gì hết, đỡ phải đoán mò.
      'Cache-Control': 'no-store, must-revalidate',
      'Service-Worker-Allowed': '/',
    });
    res.end(body);
  } catch {
    // App một trang: đường dẫn lạ trả về index.html, giống cấu hình Netlify.
    try {
      const fallback = await readFile(join(PUBLIC, 'index.html'));
      res.writeHead(200, { 'Content-Type': MIME['.html'], 'Cache-Control': 'no-store' });
      res.end(fallback);
    } catch {
      res.writeHead(404).end('Không thấy');
    }
  }
});

await rebuild('khởi động');
watchSource();
server.listen(PORT, () => {
  console.log(`\n  Bấm giờ tập luyện — dev`);
  console.log(`  http://localhost:${PORT}`);
  console.log(`  đang theo dõi src/ … Ctrl+C để dừng\n`);
});
