import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const read = (p) => readFile(resolve(ROOT, p), 'utf8');

/* ------------------------- lỗi cúp nằm ngang ---------------------------- */

test('vòng tròn tiến độ có class riêng để CSS nhắm vào', async () => {
  const html = await read('src/index.html');
  assert.match(html, /<svg class="ring-progress"/);
});

test('CSS chỉ xoay đúng vòng tròn tiến độ, không xoay icon bên trong', async () => {
  // Lỗi cũ: selector `.ring-box svg` tóm luôn icon cúp nằm trong .ring-txt,
  // rồi trải nó kín khung và xoay -90deg ⇒ cúp to đùng, nằm ngang, đè lên chữ.
  const css = await read('src/styles.css');

  const rotating = [...css.matchAll(/^([^{}\n]*\{[^}]*rotate\(-90deg\)[^}]*\})/gm)];
  assert.ok(rotating.length > 0, 'không tìm thấy luật xoay vòng tròn');

  for (const [rule] of rotating) {
    const selector = rule.split('{')[0].trim();
    assert.match(
      selector,
      /\.ring-progress/,
      `luật xoay phải nhắm vào .ring-progress, đang là "${selector}"`
    );
    assert.doesNotMatch(
      selector,
      /\.ring-box\s+svg\s*$/,
      `"${selector}" là selector con cháu — sẽ tóm luôn icon trong lòng vòng tròn`
    );
  }
});

test('icon trong lòng vòng tròn được trả về kích thước thật', async () => {
  const css = await read('src/styles.css');
  assert.match(css, /\.ring-txt svg\s*\{[^}]*transform:\s*none/);
  assert.match(css, /\.ring-txt svg\s*\{[^}]*position:\s*static/);
});

test('icon cúp vẽ dựng đứng: miệng cốc ở trên, đế ở dưới', async () => {
  const icons = await read('src/js/icons.js');
  const trophy = /trophy:[\s\S]*?\n\s{2}\w+:/.exec(icons + '\n  end:');
  assert.ok(trophy, 'không tìm thấy icon trophy');

  // Miệng cốc bắt đầu ở y≈3.5 (trên), đế kết thúc ở y≈20.5 (dưới).
  assert.match(trophy[0], /M7\.5 3\.5h9/, 'miệng cốc phải ở phía trên');
  assert.match(trophy[0], /M8\.6 20\.5h6\.8/, 'đế phải ở phía dưới');
  assert.doesNotMatch(trophy[0], /rotate|transform/, 'icon không được tự xoay');
});

/* ---------------------------- layout iPhone ------------------------------ */

test('vẫn dùng safe-area và 100dvh cho tai thỏ iPhone', async () => {
  const css = await read('src/styles.css');
  assert.match(css, /env\(safe-area-inset-top\)/);
  assert.match(css, /env\(safe-area-inset-bottom\)/);
  assert.match(css, /100dvh/);
});

test('status bar vẫn là black-translucent và có padding bù', async () => {
  const html = await read('src/index.html');
  const css = await read('src/styles.css');
  assert.match(html, /apple-mobile-web-app-status-bar-style"\s+content="black-translucent"/);
  assert.match(css, /padding:calc\(\d+px \+ var\(--sat\)\)/);
});

test('thẻ video giữ sáng không bị display:none', async () => {
  // display:none ⇒ iOS không tính là đang phát ⇒ màn hình vẫn ngủ.
  const css = await read('src/styles.css');
  const rule = /#keepVid\s*\{([^}]*)\}/.exec(css);
  assert.ok(rule, 'không tìm thấy luật #keepVid');
  assert.doesNotMatch(rule[1], /display:\s*none/);
  assert.match(rule[1], /position:\s*fixed/);
});

test('thẻ video có đủ thuộc tính iOS cần để phát ngầm', async () => {
  const html = await read('src/index.html');
  const tag = /<video[^>]*id="keepVid"[^>]*>/.exec(html);
  assert.ok(tag, 'không tìm thấy thẻ keepVid');
  for (const attr of ['muted', 'playsinline', 'loop']) {
    assert.match(tag[0], new RegExp(`\\b${attr}\\b`), `thiếu thuộc tính ${attr}`);
  }
});

/* ------------------------------- PWA ------------------------------------- */

test('giữ nguyên các thẻ meta PWA cần cho icon home screen', async () => {
  const html = await read('src/index.html');
  assert.match(html, /rel="manifest"/);
  assert.match(html, /apple-mobile-web-app-capable"\s+content="yes"/);
  assert.match(html, /rel="apple-touch-icon"/);
  assert.match(html, /viewport-fit=cover/);
});

test('giao diện viết tiếng Việt', async () => {
  const html = await read('src/index.html');
  assert.match(html, /<html lang="vi">/);
  assert.match(html, /Bấm giờ tập luyện/);
  assert.match(html, /Cấu trúc buổi tập/);
});
