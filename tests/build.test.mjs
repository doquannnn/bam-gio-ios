import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile, readdir } from 'node:fs/promises';
import { resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

import { renderHtml, OUTPUT_PATH } from '../scripts/build.mjs';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..');

/** Liệt kê mọi file .js trong src/js, kể cả thư mục con. */
async function listSourceModules(dir = resolve(ROOT, 'src/js'), prefix = 'js') {
  const entries = await readdir(dir, { withFileTypes: true });
  const files = [];
  for (const e of entries) {
    if (e.isDirectory()) files.push(...(await listSourceModules(resolve(dir, e.name), `${prefix}/${e.name}`)));
    else if (e.name.endsWith('.js')) files.push(`${prefix}/${e.name}`);
  }
  return files;
}

test('build chạy được và ra một tài liệu HTML hoàn chỉnh', async () => {
  const { html } = await renderHtml();
  assert.match(html, /<!DOCTYPE html>/i);
  assert.match(html, /<html lang="vi">/);
  assert.match(html, /<\/html>/);
});

test('không còn mốc @inject nào sót lại', async () => {
  const { html } = await renderHtml();
  assert.doesNotMatch(html, /@inject:/);
});

test('mọi module trong src/js đều được gộp vào, không bỏ sót file nào', async () => {
  const { moduleIds } = await renderHtml();
  const onDisk = await listSourceModules();
  assert.deepEqual([...moduleIds].sort(), onDisk.sort());
});

test('KHÔNG có tham chiếu ra ngoài — app phải chạy được offline trong phòng gym', async () => {
  const { html } = await renderHtml();
  assert.doesNotMatch(html, /(?:src|href)\s*=\s*["']https?:/i, 'có tài nguyên gọi ra mạng');
  assert.doesNotMatch(html, /@import\s+url\(\s*["']?https?:/i, 'CSS import từ mạng');
  assert.doesNotMatch(html, /<script[^>]+\bsrc\s*=/i, 'có script ngoài');
  assert.doesNotMatch(html, /<link[^>]+rel\s*=\s*["']stylesheet/i, 'có stylesheet ngoài');
});

test('không có dependency runtime nào lọt vào bundle', async () => {
  const { html } = await renderHtml();
  assert.doesNotMatch(html, /\bfrom\s+["'](?!\.)[a-z@]/i, 'import từ package ngoài');
  assert.doesNotMatch(html, /\brequire\(["'](?!js\/)/, 'require package ngoài');
  // URL tuyệt đối ở vị trí code (trong nháy hoặc trong url()) — trong lời chú
  // thích thì vô hại nên không tính.
  assert.doesNotMatch(html, /["'(]\s*https?:\/\//i, 'có URL tuyệt đối trong code');
});

test('chỉ có đúng một khối <script> và một khối <style>', async () => {
  const { html } = await renderHtml();
  assert.equal((html.match(/<script\b/gi) || []).length, 1);
  assert.equal((html.match(/<style\b/gi) || []).length, 1);
});

test('bundle gọi đúng module entry', async () => {
  const { html } = await renderHtml();
  assert.match(html, /__require\("js\/app\.js"\)/);
});

test('build cho ra kết quả y hệt nhau qua nhiều lần chạy', async () => {
  const a = await renderHtml();
  const b = await renderHtml();
  assert.equal(a.html, b.html, 'build phải tất định, nếu không hash cache sw sẽ nhảy lung tung');
});

test('public/index.html trên đĩa đang khớp với src/ — nhớ chạy `npm run build`', async () => {
  const { html } = await renderHtml();
  const onDisk = await readFile(OUTPUT_PATH, 'utf8');
  assert.equal(
    onDisk,
    html,
    'public/index.html lệch với src/. Chạy `npm run build` rồi commit lại.'
  );
});

test('file sinh ra có cảnh báo đừng sửa tay', async () => {
  const { html } = await renderHtml();
  assert.match(html, /ĐỪNG SỬA TAY/);
  assert.match(html, /npm run build/);
});

test('mọi id mà JS đi tìm đều tồn tại trong HTML', async () => {
  // Bắt lỗi gõ sai id giữa markup và code — thứ mà chỉ mở app lên mới lộ ra.
  const { html } = await renderHtml();
  const sources = await Promise.all(
    (await listSourceModules()).map((id) => readFile(resolve(ROOT, 'src', id), 'utf8'))
  );
  const template = await readFile(resolve(ROOT, 'src/index.html'), 'utf8');
  const allSource = sources.join('\n');

  const declared = new Set(
    [...template.matchAll(/\bid="([^"]+)"/g), ...allSource.matchAll(/\bid="([^"]+)"/g)].map(
      (m) => m[1]
    )
  );
  const referenced = [...allSource.matchAll(/byId\(\s*'([^']+)'\s*\)/g)].map((m) => m[1]);

  assert.ok(referenced.length > 10, 'không quét được lời gọi byId nào — regex hỏng?');
  for (const id of new Set(referenced)) {
    assert.ok(declared.has(id), `byId('${id}') nhưng không chỗ nào tạo id đó`);
  }
});

test('ASSETS trong sw.js khớp với file thật trong public/', async () => {
  const sw = await readFile(resolve(ROOT, 'public/sw.js'), 'utf8');
  const listed = [...sw.matchAll(/'\.\/([^']+)'/g)].map((m) => m[1]).filter(Boolean);
  const onDisk = (await readdir(resolve(ROOT, 'public'))).filter((f) => f !== 'sw.js');
  for (const file of onDisk) {
    assert.ok(listed.includes(file), `public/${file} chưa có trong ASSETS của sw.js`);
  }
});
