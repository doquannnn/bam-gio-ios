#!/usr/bin/env node
/**
 * Build: src/  →  public/index.html
 *
 * VÌ SAO CÓ BƯỚC NÀY. Ràng buộc của dự án là file deploy phải là MỘT file duy
 * nhất, không request phụ, mở bằng file:// cũng chạy, và không có dependency
 * runtime nào. Nhưng viết cả app trong một file thì không test được và càng
 * ngày càng khó sửa. Nên: source chia module ESM trong src/, build gộp lại
 * thành đúng một file trong public/. Cả hai yêu cầu đều được giữ.
 *
 * KHÔNG SỬA TAY public/index.html — mọi thay đổi sẽ bị build ghi đè. Sửa trong
 * src/ rồi chạy `npm run build`.
 *
 * Bộ gộp module ở đây cố tình bé và ngu: nó chỉ hiểu đúng tập cú pháp mà src/
 * đang dùng, và ném lỗi rõ ràng khi gặp thứ lạ. Như vậy tốt hơn là kéo về một
 * bundler thật chỉ để gộp mười file.
 */

import { readFile, writeFile, mkdir } from 'node:fs/promises';
import { dirname, resolve, relative, posix } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const SRC = resolve(ROOT, 'src');
const OUT = resolve(ROOT, 'public/index.html');
const ENTRY = resolve(SRC, 'js/app.js');

/* ------------------------------------------------------------------ *
 * Cú pháp được hỗ trợ. Bất cứ dạng import/export nào khác đều bị chặn.
 * ------------------------------------------------------------------ */
const RE = {
  importNamed: /^import\s*\{([^}]*)\}\s*from\s*['"]([^'"]+)['"];?\s*$/,
  importBare: /^import\s+['"]([^'"]+)['"];?\s*$/,
  exportDecl: /^export\s+(?:async\s+)?(?:function|class|const|let|var)\s+([A-Za-z_$][\w$]*)/,
  exportList: /^export\s*\{([^}]*)\}\s*;?\s*$/,
  anyImport: /^import\b/,
  anyExport: /^export\b/,
};

/** Id của module = đường dẫn tương đối so với src/, luôn dùng dấu `/`. */
const idOf = (absPath) => relative(SRC, absPath).split(/[\\/]/).join('/');

/**
 * Đọc và biến đổi một module ESM thành thân hàm dùng __require.
 * @param {string} absPath
 * @returns {Promise<{id:string, deps:string[], body:string}>}
 */
async function loadModule(absPath) {
  const id = idOf(absPath);
  const source = await readFile(absPath, 'utf8');
  const lines = source.split('\n');
  /** @type {string[]} */
  const deps = [];
  /** @type {string[]} */
  const exported = [];
  /** @type {string[]} */
  const out = [];

  lines.forEach((line, i) => {
    const where = `${id}:${i + 1}`;

    const named = RE.importNamed.exec(line);
    if (named) {
      const spec = resolveSpecifier(absPath, named[2], where);
      deps.push(spec);
      const bindings = named[1]
        .split(',')
        .map((s) => s.trim())
        .filter(Boolean)
        .map((s) => {
          const m = /^([A-Za-z_$][\w$]*)(?:\s+as\s+([A-Za-z_$][\w$]*))?$/.exec(s);
          if (!m) fail(`import không đọc được: "${s}"`, where);
          return m[2] ? `${m[1]}: ${m[2]}` : m[1];
        });
      out.push(`const { ${bindings.join(', ')} } = __require(${JSON.stringify(spec)});`);
      return;
    }

    const bare = RE.importBare.exec(line);
    if (bare) {
      const spec = resolveSpecifier(absPath, bare[1], where);
      deps.push(spec);
      out.push(`__require(${JSON.stringify(spec)});`);
      return;
    }

    if (RE.anyImport.test(line)) {
      fail(
        'chỉ hỗ trợ `import { a, b } from "./x.js";` trên một dòng ' +
          '(không default, không namespace, không xuống dòng)',
        where
      );
    }

    const decl = RE.exportDecl.exec(line);
    if (decl) {
      exported.push(decl[1]);
      out.push(line.replace(/^export\s+/, ''));
      return;
    }

    const list = RE.exportList.exec(line);
    if (list) {
      for (const part of list[1].split(',').map((s) => s.trim()).filter(Boolean)) {
        const m = /^([A-Za-z_$][\w$]*)(?:\s+as\s+([A-Za-z_$][\w$]*))?$/.exec(part);
        if (!m) fail(`export không đọc được: "${part}"`, where);
        exported.push(m[2] || m[1]);
      }
      out.push(`/* export { ${list[1].trim()} } */`);
      return;
    }

    if (RE.anyExport.test(line)) {
      fail(
        'chỉ hỗ trợ `export const/let/var/function/class Tên` hoặc `export { a, b };` ' +
          '(không export default, không re-export)',
        where
      );
    }

    out.push(line);
  });

  if (exported.length) {
    const pairs = [...new Set(exported)].map((n) => `${n}: ${n}`).join(', ');
    out.push('', `Object.assign(__exports, { ${pairs} });`);
  }

  return { id, deps, body: out.join('\n') };
}

/** Giải đường dẫn tương đối trong import về id module. */
function resolveSpecifier(fromFile, spec, where) {
  if (!spec.startsWith('.')) {
    fail(`chỉ import được đường dẫn tương đối, gặp "${spec}"`, where);
  }
  if (!spec.endsWith('.js')) {
    fail(`import phải ghi đủ đuôi .js, gặp "${spec}"`, where);
  }
  return posix.normalize(posix.join(posix.dirname(idOf(fromFile)), spec));
}

function fail(message, where) {
  throw new Error(`[build] ${where}: ${message}`);
}

/** Duyệt cả đồ thị module từ entry, phát hiện import vòng. */
async function collectModules(entryAbs) {
  /** @type {Map<string, {id:string, deps:string[], body:string}>} */
  const modules = new Map();
  /** @type {string[]} */
  const stack = [];

  async function visit(absPath) {
    const id = idOf(absPath);
    if (modules.has(id)) return;
    if (stack.includes(id)) {
      throw new Error(`[build] import vòng: ${[...stack, id].join(' → ')}`);
    }
    stack.push(id);
    const mod = await loadModule(absPath);
    modules.set(id, mod);
    for (const dep of mod.deps) await visit(resolve(SRC, dep));
    stack.pop();
  }

  await visit(entryAbs);
  return modules;
}

/** Gộp các module thành một IIFE tự chứa. */
function bundle(modules, entryId) {
  const parts = [...modules.values()]
    .sort((a, b) => a.id.localeCompare(b.id)) // thứ tự cố định ⇒ build tất định
    .map(
      (m) =>
        `__def(${JSON.stringify(m.id)}, function (__exports, __require) {\n${m.body}\n});`
    );

  return `(function () {
'use strict';
/* Runtime module bé xíu do scripts/build.mjs sinh ra. */
var __mods = Object.create(null);
var __cache = Object.create(null);
function __def(id, fn) { __mods[id] = fn; }
function __require(id) {
  if (__cache[id]) return __cache[id];
  var exports = (__cache[id] = {});
  __mods[id](exports, __require);
  return exports;
}

${parts.join('\n\n')}

__require(${JSON.stringify(entryId)});
})();`;
}

const BANNER = `<!--
  ⚠️  FILE NÀY DO MÁY SINH RA — ĐỪNG SỬA TAY.
  Nguồn ở src/ (src/index.html, src/styles.css, src/js/**). Sửa xong chạy:
      npm run build
  Mọi thay đổi gõ thẳng vào đây sẽ bị ghi đè ở lần build kế tiếp.
-->
`;

/**
 * Dựng nội dung file đích nhưng KHÔNG ghi ra đĩa.
 * Tách riêng để test kiểm được kết quả build mà không đụng vào public/.
 * @returns {Promise<{html:string, moduleCount:number, moduleIds:string[]}>}
 */
export async function renderHtml() {
  const [template, css] = await Promise.all([
    readFile(resolve(SRC, 'index.html'), 'utf8'),
    readFile(resolve(SRC, 'styles.css'), 'utf8'),
  ]);

  const modules = await collectModules(ENTRY);
  const js = bundle(modules, idOf(ENTRY));

  // Nội dung nhúng thẳng vào <style>/<script> nên không được chứa thẻ đóng.
  if (/<\/style/i.test(css)) throw new Error('[build] styles.css chứa "</style"');
  if (/<\/script/i.test(js)) throw new Error('[build] bundle chứa "</script"');

  for (const marker of ['/* @inject:styles */', '/* @inject:script */']) {
    if (!template.includes(marker)) {
      throw new Error(`[build] src/index.html thiếu mốc ${marker}`);
    }
  }

  const html =
    BANNER +
    template
      .replace('/* @inject:styles */', () => '\n' + css.trim() + '\n')
      .replace('/* @inject:script */', () => '\n' + js + '\n');

  return { html, moduleCount: modules.size, moduleIds: [...modules.keys()] };
}

/** Đường dẫn file đích, để test so sánh với bản đang nằm trên đĩa. */
export const OUTPUT_PATH = OUT;

export async function build() {
  const { html, moduleCount } = await renderHtml();
  await mkdir(dirname(OUT), { recursive: true });
  await writeFile(OUT, html);
  return {
    modules: moduleCount,
    bytes: Buffer.byteLength(html),
    out: relative(ROOT, OUT),
  };
}

// Chạy trực tiếp: `node scripts/build.mjs`
if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  build().then(
    (r) => {
      const kb = (r.bytes / 1024).toFixed(1);
      console.log(`[build] ${r.modules} module → ${r.out} (${kb} kB)`);
    },
    (err) => {
      console.error(err.message || err);
      process.exit(1);
    }
  );
}
