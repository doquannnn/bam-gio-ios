// @ts-check
/**
 * Lưu cài đặt người dùng.
 *
 * CHỈ lưu cài đặt — không bao giờ lưu state đang chạy của bộ đếm. Thời gian
 * luôn tính lại từ đồng hồ thực (xem engine.js).
 *
 * Kho lưu được tiêm vào nên test chạy được mà không cần localStorage thật,
 * và app không vỡ khi Safari chặn storage (chế độ riêng tư, hết quota).
 */

import { sanitizeConfig } from './schedule.js';

export const STORAGE_KEY = 'bamgio.v1';

/**
 * @typedef {import('./schedule.js').Config} Config
 * @typedef {{settings:Config, muted:boolean, keepAwake:boolean, mixAudio:boolean, liveActivity:boolean}} Prefs
 * @typedef {{getItem(k:string):string|null, setItem(k:string,v:string):void}} StorageLike
 */

/**
 * Kho giả lập, dùng khi không có localStorage. Ghi vào đây là mất khi đóng app,
 * nhưng app vẫn chạy bình thường thay vì ném lỗi.
 * @returns {StorageLike}
 */
export function memoryStorage() {
  /** @type {Map<string,string>} */
  const map = new Map();
  return {
    getItem: (k) => (map.has(k) ? /** @type {string} */ (map.get(k)) : null),
    setItem: (k, v) => void map.set(k, v),
  };
}

/**
 * @param {StorageLike} [storage]
 */
export function createPrefs(storage) {
  const store = storage || memoryStorage();

  /**
   * Đọc cài đặt đã lưu. JSON hỏng, thiếu khoá, hay giá trị ngoài biên đều được
   * chữa lành về mặc định thay vì ném lỗi.
   * @returns {Prefs}
   */
  function load() {
    let raw = null;
    try {
      raw = JSON.parse(store.getItem(STORAGE_KEY) || '{}');
    } catch {
      raw = null;
    }
    const o = raw && typeof raw === 'object' ? raw : {};
    return {
      settings: sanitizeConfig(o),
      muted: o.muted === true,
      // Mặc định BẬT giữ màn hình sáng: chỉ tắt khi người dùng chủ động tắt.
      keepAwake: o.keepAwake !== false,
      // Mặc định BẬT trộn tiếng: mở app không được phép cắt nhạc đang nghe.
      mixAudio: o.mixAudio !== false,
      // Mặc định TẮT thẻ màn hình khoá: bật lên là giành chỗ Now Playing của
      // app nhạc, và nút tai nghe cũng đổi chủ. Phải do người dùng tự chọn.
      liveActivity: o.liveActivity === true,
    };
  }

  /**
   * Ghi cài đặt. Storage đầy hoặc bị chặn thì im lặng bỏ qua — mất cài đặt
   * còn hơn là vỡ app giữa buổi tập.
   * @param {Prefs} prefs
   */
  function save(prefs) {
    try {
      store.setItem(
        STORAGE_KEY,
        JSON.stringify({
          ...sanitizeConfig(prefs.settings),
          muted: prefs.muted === true,
          keepAwake: prefs.keepAwake !== false,
          mixAudio: prefs.mixAudio !== false,
          liveActivity: prefs.liveActivity === true,
        })
      );
      return true;
    } catch {
      return false;
    }
  }

  return { load, save };
}
