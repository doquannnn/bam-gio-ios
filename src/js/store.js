// @ts-check
/**
 * Kho cài đặt của app (số rep, thời gian, tắt tiếng, giữ màn hình sáng).
 *
 * KHÔNG chứa state đang chạy của bộ đếm — cái đó thuộc về engine.js và không
 * bao giờ được ghi xuống đĩa.
 *
 * Mọi thay đổi đều ghi xuống prefs ngay và báo cho người đăng ký.
 */

import { LIMITS } from './schedule.js';
import { clamp } from './format.js';

/** @typedef {import('./schedule.js').Config} Config */
/** @typedef {import('./prefs.js').Prefs} Prefs */

/**
 * @param {{load: () => Prefs, save: (p: Prefs) => boolean}} prefs
 */
export function createStore(prefs) {
  /** @type {Prefs} */
  let state = prefs.load();
  /** @type {Function[]} */
  const subs = [];

  function notify() {
    for (const fn of subs.slice()) fn(state);
  }

  function commit(next) {
    state = next;
    prefs.save(state);
    notify();
  }

  /** Ảnh chụp hiện tại. Đừng sửa trực tiếp object trả về. */
  function get() {
    return state;
  }

  /**
   * Đổi một cài đặt số. Tự kẹp về biên hợp lệ.
   * @param {keyof Config} key
   * @param {number} value
   */
  function setSetting(key, value) {
    const lim = LIMITS[key];
    if (!lim) return;
    const v = clamp(Math.round(value), lim.min, lim.max);
    if (state.settings[key] === v) return;
    commit({ ...state, settings: { ...state.settings, [key]: v } });
  }

  /**
   * Cộng thêm `delta` vào một cài đặt (nút +/−).
   * @param {keyof Config} key
   * @param {number} delta
   */
  function bumpSetting(key, delta) {
    setSetting(key, state.settings[key] + delta);
  }

  /** @param {boolean} v */
  function setMuted(v) {
    if (state.muted === v) return;
    commit({ ...state, muted: v });
  }

  /** @param {boolean} v */
  function setKeepAwake(v) {
    if (state.keepAwake === v) return;
    commit({ ...state, keepAwake: v });
  }

  /**
   * Bật/tắt trộn tiếng với app khác (YouTube, Apple Music…).
   * Xem audio.js: bật thì nhạc app khác chạy tiếp nhưng bíp theo công tắc
   * Silent; tắt thì ngược lại.
   * @param {boolean} v
   */
  function setMixAudio(v) {
    if (state.mixAudio === v) return;
    commit({ ...state, mixAudio: v });
  }

  /**
   * Bật/tắt thẻ Live Activity ở màn hình khoá (Media Session — xem live.js).
   * @param {boolean} v
   */
  function setLiveActivity(v) {
    if (state.liveActivity === v) return;
    commit({ ...state, liveActivity: v });
  }

  /**
   * @param {Function} fn
   * @returns {() => void} hàm huỷ đăng ký
   */
  function subscribe(fn) {
    subs.push(fn);
    return () => {
      const i = subs.indexOf(fn);
      if (i >= 0) subs.splice(i, 1);
    };
  }

  return {
    get,
    setSetting,
    bumpSetting,
    setMuted,
    setKeepAwake,
    setMixAudio,
    setLiveActivity,
    subscribe,
  };
}
