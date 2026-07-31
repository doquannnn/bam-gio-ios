#!/usr/bin/env node
/**
 * Sinh lại src/js/wake-video.js — video mồi giữ màn hình sáng.
 *
 * VÌ SAO PHẢI KÉO DÀI CLIP. Bản gốc dài đúng 1 giây. Đo trên trình duyệt thật:
 * phát hết 1 giây là dừng hẳn (paused = true, currentTime = 0) — thuộc tính
 * `loop` không cứu được, và chỉ phát được ~8% thời gian. Lớp B coi như chết,
 * màn hình lại ngủ giữa pha nghỉ.
 *
 * Cách chữa: kéo dài clip ra 1 tiếng để nó KHÔNG BAO GIỜ phải lặp trong một
 * buổi tập. Không cần encoder — vẫn đúng 5 khung hình cũ, chỉ sửa các trường
 * thời lượng trong atom MP4 để mỗi khung hiện lâu hơn:
 *
 *   mvhd.duration, tkhd.duration, elst.segmentDuration   (timescale 1000)
 *   mdhd.duration                                        (timescale 10240)
 *   stts.sampleDelta                                     (mỗi khung dài bao lâu)
 *
 * Dữ liệu ảnh trong mdat không đụng tới, nên file vẫn hợp lệ và vẫn bé xíu.
 *
 * WebM giữ nguyên 1 giây: nó chỉ dùng cho trình duyệt không giải mã được H.264
 * (hiếm, và không phải iOS — nơi vấn đề thực sự xảy ra). Ở đó vẫn còn `loop`,
 * lưới tua ngược và watchdog trong wake.js đỡ.
 *
 *     node scripts/make-wake-video.mjs
 */

import { readFile, writeFile } from 'node:fs/promises';
import { resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const TARGET = resolve(ROOT, 'src/js/wake-video.js');

/** Kéo clip 1 giây thành 1 tiếng — dài hơn mọi buổi tập có thật. */
const STRETCH = 3600;

/** Duyệt cây atom MP4, trả về [{type, offset, size}]. */
function walkAtoms(buf, start = 0, end = buf.length, depth = 0) {
  const CONTAINERS = new Set(['moov', 'trak', 'mdia', 'minf', 'stbl', 'edts', 'dinf']);
  const found = [];
  let off = start;
  while (off < end - 8) {
    const size = buf.readUInt32BE(off);
    const type = buf.toString('latin1', off + 4, off + 8);
    if (size < 8) break;
    found.push({ type, offset: off, size });
    if (CONTAINERS.has(type)) found.push(...walkAtoms(buf, off + 8, off + size, depth + 1));
    off += size;
  }
  return found;
}

/** Nhân một uint32 big-endian tại `at` lên `factor` lần, có kiểm tra tràn. */
function scaleU32(buf, at, factor, label) {
  const before = buf.readUInt32BE(at);
  const after = before * factor;
  if (!Number.isSafeInteger(after) || after > 0xffffffff) {
    throw new Error(`[wake-video] ${label} tràn uint32: ${before} × ${factor}`);
  }
  buf.writeUInt32BE(after, at);
  return { label, before, after };
}

function stretchMp4(base64, factor) {
  const buf = Buffer.from(base64, 'base64');
  const atoms = walkAtoms(buf);
  const at = (type) => {
    const a = atoms.find((x) => x.type === type);
    if (!a) throw new Error(`[wake-video] không tìm thấy atom ${type}`);
    return a.offset;
  };

  // Vị trí các trường tính từ đầu atom, theo ISO/IEC 14496-12 (đều là bản v0).
  const changes = [
    scaleU32(buf, at('mvhd') + 24, factor, 'mvhd.duration'),
    scaleU32(buf, at('tkhd') + 28, factor, 'tkhd.duration'),
    scaleU32(buf, at('elst') + 16, factor, 'elst.segmentDuration'),
    scaleU32(buf, at('mdhd') + 24, factor, 'mdhd.duration'),
    scaleU32(buf, at('stts') + 20, factor, 'stts.sampleDelta'),
  ];

  // Kiểm chứng: mdhd.duration phải bằng số khung × độ dài mỗi khung.
  const sampleCount = buf.readUInt32BE(at('stts') + 16);
  const sampleDelta = buf.readUInt32BE(at('stts') + 20);
  const mdhdDuration = buf.readUInt32BE(at('mdhd') + 24);
  if (sampleCount * sampleDelta !== mdhdDuration) {
    throw new Error(
      `[wake-video] bảng thời gian lệch: ${sampleCount} × ${sampleDelta} ≠ ${mdhdDuration}`
    );
  }

  const seconds = mdhdDuration / buf.readUInt32BE(at('mdhd') + 20);
  return { base64: buf.toString('base64'), changes, seconds, sampleCount };
}

const TEMPLATE = (mp4, webm, meta) => `// @ts-check
/**
 * Video 1px nhúng sẵn, dùng làm lớp chống ngủ màn hình (xem wake.js).
 *
 * ⚠️  FILE NÀY DO MÁY SINH RA — chạy \`node scripts/make-wake-video.mjs\` để tạo lại.
 *
 * Vì sao có 2 định dạng: Safari/iOS chỉ chắc chắn giải mã được H.264, còn bản
 * Chromium không kèm codec độc quyền thì chỉ có WebM/VP8.
 *
 * MP4 đã được kéo dài thành ${meta.seconds / 60} phút (${meta.sampleCount} khung hình,
 * mỗi khung hiện rất lâu) để trong một buổi tập nó KHÔNG BAO GIỜ phải lặp —
 * đo được rằng lặp là trình duyệt dừng hẳn và lớp chống ngủ chết theo.
 * WebM vẫn dài 1 giây, chỉ dùng cho trình duyệt không có H.264.
 *
 * File này chỉ chứa dữ liệu — đừng thêm logic vào đây.
 */

export const TINY_MP4 =
  '${mp4}';

export const TINY_WEBM =
  '${webm}';

/**
 * Chọn nguồn video hợp với trình duyệt đang chạy.
 * @param {HTMLVideoElement} video
 * @returns {string}
 */
export function pickVideoSource(video) {
  const canMp4 =
    typeof video.canPlayType === 'function' &&
    video.canPlayType('video/mp4; codecs="avc1.42E01E"') !== '';
  return canMp4 ? TINY_MP4 : TINY_WEBM;
}
`;

const current = await readFile(TARGET, 'utf8');
const grab = (name) => {
  const m = new RegExp(`${name} =\\s*'data:video/(?:mp4|webm);base64,([^']+)'`).exec(current);
  if (!m) throw new Error(`[wake-video] không đọc được ${name} trong file hiện tại`);
  return m[1];
};

const webm = grab('TINY_WEBM');
const { base64, changes, seconds, sampleCount } = stretchMp4(grab('TINY_MP4'), STRETCH);

await writeFile(
  TARGET,
  TEMPLATE(`data:video/mp4;base64,${base64}`, `data:video/webm;base64,${webm}`, {
    seconds,
    sampleCount,
  })
);

console.log(`[wake-video] MP4 → ${seconds}s (${seconds / 60} phút), ${sampleCount} khung hình`);
for (const c of changes) console.log(`  ${c.label}: ${c.before} → ${c.after}`);
console.log(`  kích thước base64: ${base64.length} ký tự`);
