// @ts-check
/**
 * Định dạng & số học thuần — không đụng DOM, không đụng thời gian thực.
 * Mọi thứ trong file này phải là hàm thuần để test được dễ dàng.
 */

/**
 * Ép `v` về trong khoảng [min, max].
 * @param {number} v
 * @param {number} min
 * @param {number} max
 * @returns {number}
 */
export function clamp(v, min, max) {
  return Math.max(min, Math.min(max, v));
}

/**
 * Số giây → "m:ss" (dưới 1 giờ) hoặc "h:mm:ss".
 * Làm tròn về số nguyên gần nhất và không bao giờ trả số âm.
 * @param {number} seconds
 * @returns {string}
 */
export function fmt(seconds) {
  const s = Math.max(0, Math.round(Number.isFinite(seconds) ? seconds : 0));
  const h = Math.floor(s / 3600);
  const m = Math.floor((s % 3600) / 60);
  const x = s % 60;
  const p = (n) => String(n).padStart(2, '0');
  return h > 0 ? `${h}:${p(m)}:${p(x)}` : `${m}:${p(x)}`;
}

/**
 * Mili giây → chuỗi hiển thị, làm tròn LÊN.
 * Dùng cho "còn lại": còn 0.2s vẫn phải hiện 1 chứ không phải 0.
 * @param {number} ms
 * @returns {string}
 */
export function fmtRemainMs(ms) {
  return fmt(Math.ceil(Math.max(0, ms) / 1000));
}

/**
 * Mili giây → chuỗi hiển thị, làm tròn XUỐNG.
 * Dùng cho "đã qua": mới chạy 0.9s thì vẫn là 0 giây.
 * @param {number} ms
 * @returns {string}
 */
export function fmtElapsedMs(ms) {
  return fmt(Math.floor(Math.max(0, ms) / 1000));
}

/**
 * Đọc số nguyên người dùng gõ vào ô input. Rác → null.
 * @param {string} raw
 * @returns {number|null}
 */
export function parseCount(raw) {
  const digits = String(raw).replace(/[^0-9]/g, '');
  if (digits === '') return null;
  const n = parseInt(digits, 10);
  return Number.isFinite(n) ? n : null;
}
