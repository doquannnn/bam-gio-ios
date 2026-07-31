#!/usr/bin/env node
/* ============================================================================
   stamp-sw.mjs — chạy tự động trước mỗi lần deploy (xem netlify.toml).

   Việc 1: tính hash nội dung public/ rồi ghi vào `const CACHE` trong sw.js.
           → không bao giờ phải nhớ tăng version bằng tay; iPhone luôn nhận
             đúng bản mới vì tên cache đổi ⇒ SW install lại ⇒ xoá cache cũ.

   Việc 2: đối chiếu danh sách ASSETS trong sw.js với file thật trong public/.
           Lệch là báo lỗi và dừng deploy — thiếu file trong ASSETS thì offline
           mode câm lặng hỏng, rất khó phát hiện. Deploy thất bại không tốn
           credit nên chặn ở đây là an toàn.
   ========================================================================== */

import { createHash } from 'node:crypto';
import { readFileSync, writeFileSync, readdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { join, dirname } from 'node:path';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..');
const PUB = join(ROOT, 'public');
const SW = join(PUB, 'sw.js');

const fail = msg => { console.error('\n✖ stamp-sw: ' + msg + '\n'); process.exit(1); };

/* --- đọc sw.js --- */
let sw = readFileSync(SW, 'utf8');

const mCache = sw.match(/const CACHE = '([^']*)';/);
if (!mCache) fail("không tìm thấy dòng `const CACHE = '...';` trong public/sw.js");

const mAssets = sw.match(/const ASSETS = \[([\s\S]*?)\];/);
if (!mAssets) fail('không tìm thấy mảng ASSETS trong public/sw.js');

const listed = [...mAssets[1].matchAll(/'\.\/([^']*)'/g)]
  .map(m => m[1])
  .filter(Boolean);                       // bỏ './' (trang gốc)

/* --- file thật trên đĩa (không tính sw.js) --- */
const onDisk = readdirSync(PUB)
  .filter(f => f !== 'sw.js' && !f.startsWith('.'))
  .sort();

const missing = onDisk.filter(f => !listed.includes(f));
const extra = listed.filter(f => !onDisk.includes(f));

if (missing.length) fail('có file trong public/ nhưng thiếu trong ASSETS của sw.js: ' + missing.join(', '));
if (extra.length) fail('ASSETS của sw.js trỏ tới file không tồn tại: ' + extra.join(', '));

/* --- hash toàn bộ nội dung để làm version --- */
const h = createHash('sha256');
for (const f of onDisk) h.update(f).update(readFileSync(join(PUB, f)));
const version = h.digest('hex').slice(0, 10);
const name = `bamgio-${version}`;

if (mCache[1] === name) {
  console.log(`✓ stamp-sw: cache đã đúng (${name}), không đổi gì`);
  process.exit(0);
}

sw = sw.replace(mCache[0], `const CACHE = '${name}';`);
writeFileSync(SW, sw);
console.log(`✓ stamp-sw: ${mCache[1]} → ${name} (${onDisk.length} file)`);
