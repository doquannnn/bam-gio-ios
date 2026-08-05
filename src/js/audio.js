// @ts-check
/**
 * Tiếng bíp bằng Web Audio — không có file âm thanh nào phải tải về.
 *
 * BA CÁI BẪY TRÊN iOS, đừng gỡ:
 *  1. AudioContext phải được tạo/resume TRONG một cử chỉ chạm, nếu không iOS
 *     chặn thẳng. Vì thế `unlock()` được gọi ở mọi nút bấm phát ra tiếng.
 *  2. navigator.audioSession.type quyết định beep có kêu khi gạt công tắc
 *     Silent hay không. Chỉ Safari có, nên phải bọc try/catch.
 *  3. Cùng thuộc tính đó cũng quyết định nhạc của app khác (YouTube, Apple
 *     Music) có bị iOS dừng hay không — xem mục ngay dưới.
 *
 * ĐÁNH ĐỔI KHÔNG THỂ TRÁNH — iOS không cho cả hai cùng lúc:
 *
 *   'transient'  nhạc app khác chạy tiếp, bíp chèn lên trên,
 *                NHƯNG gạt Silent là mất tiếng bíp.
 *   'playback'   bíp kêu cả khi gạt Silent,
 *                NHƯNG iOS dừng nhạc app khác và không cho chạy lại.
 *
 * Vì sao không có lựa chọn thứ ba: WebKit ánh xạ 'transient' và 'ambient' về
 * cùng một category AVAudioSession là AmbientSound (trộn được với app khác,
 * theo công tắc Silent), còn 'playback' về MediaPlayback (độc chiếm, bỏ qua
 * công tắc Silent). Web API không mở ra tổ hợp Playback + mixWithOthers, nên
 * đây là hết mức làm được. Người dùng chọn bằng công tắc "Nghe nhạc app khác"
 * ở màn hình cài đặt.
 *
 * Dùng 'transient' chứ không phải 'ambient' cho chế độ trộn: đúng nghĩa hơn
 * (tiếng báo ngắn chèn lên nhạc nền) và nếu sau này trình duyệt làm được
 * ducking thì nhạc tự nhỏ xuống lúc bíp. Trên WebKit hiện tại hai giá trị này
 * như nhau, nên không mất gì.
 */

import { PHASE } from './schedule.js';

/** Loại session cho chế độ trộn tiếng với app khác. */
export const SESSION_MIX = 'transient';
/** Loại session cho chế độ ưu tiên bíp (độc chiếm âm thanh thiết bị). */
export const SESSION_SOLO = 'playback';
/** Giá trị lùi khi trình duyệt chưa biết 'transient' — cũng là loại trộn được. */
export const SESSION_MIX_FALLBACK = 'ambient';

/**
 * @param {{isMuted: () => boolean, mixWithOthers?: () => boolean, win?: any}} deps
 */
export function createAudio(deps) {
  const isMuted = deps.isMuted;
  const mixWithOthers = deps.mixWithOthers || (() => false);
  const win = deps.win || (typeof window !== 'undefined' ? window : null);

  /** @type {AudioContext|null} */
  let ctx = null;

  /**
   * Đặt loại audio session theo lựa chọn hiện tại của người dùng.
   *
   * KHÔNG cần cử chỉ chạm — chỉ đặt category chứ không kích hoạt session, nên
   * gọi được ngay lúc mở app. Gọi lại mỗi khi công tắc đổi.
   *
   * @returns {string|null} loại đang thực sự có hiệu lực, null nếu không hỗ trợ
   */
  function applySession() {
    if (!win) return null;
    try {
      const navRef = win.navigator;
      if (!navRef || !('audioSession' in navRef)) return null;
      const want = mixWithOthers() ? SESSION_MIX : SESSION_SOLO;
      navRef.audioSession.type = want;
      // Thuộc tính này là enum của WebIDL: gán giá trị lạ thì bị BỎ QUA im lặng
      // chứ không ném lỗi. Đọc lại mới biết có ăn hay không, và lùi về
      // 'ambient' cho trình duyệt cũ chưa biết 'transient'.
      if (want === SESSION_MIX && navRef.audioSession.type !== want) {
        navRef.audioSession.type = SESSION_MIX_FALLBACK;
      }
      return navRef.audioSession.type;
    } catch {
      /* chỉ Safari mới có, các trình duyệt khác bỏ qua */
      return null;
    }
  }

  /**
   * Tạo hoặc đánh thức AudioContext. Trả null nếu trình duyệt không cho.
   * @returns {AudioContext|null}
   */
  function unlock() {
    if (!win) return null;
    try {
      applySession();
      const Ctor = win.AudioContext || win.webkitAudioContext;
      if (!Ctor) return null;
      if (!ctx) ctx = new Ctor();
      if (ctx && ctx.state === 'suspended') ctx.resume();
      return ctx;
    } catch {
      return null;
    }
  }

  /**
   * Một nốt đơn.
   * @param {number} freq   tần số Hz
   * @param {number} [dur]  độ dài giây
   * @param {number} [delay] hoãn bao lâu tính từ bây giờ
   * @param {OscillatorType} [type]
   * @param {number} [vol]  0..1
   */
  function tone(freq, dur = 0.12, delay = 0, type = 'sine', vol = 0.4) {
    if (isMuted()) return;
    const c = unlock();
    if (!c) return;
    try {
      const t0 = c.currentTime + delay;
      const osc = c.createOscillator();
      const gain = c.createGain();
      osc.type = type;
      osc.frequency.setValueAtTime(freq, t0);
      // Bao biên độ bằng ramp mũ để không nghe thấy tiếng "cạch" đầu/cuối nốt.
      gain.gain.setValueAtTime(0.0001, t0);
      gain.gain.exponentialRampToValueAtTime(vol, t0 + 0.015);
      gain.gain.exponentialRampToValueAtTime(0.0001, t0 + dur);
      osc.connect(gain);
      gain.connect(c.destination);
      osc.start(t0);
      osc.stop(t0 + dur + 0.05);
    } catch {
      /* context chết giữa chừng — không đáng để làm vỡ buổi tập */
    }
  }

  /** Bíp đếm ngược 3-2-1. */
  function countdown() {
    tone(880, 0.09, 0, 'square', 0.32);
  }

  /**
   * Chuông báo đổi pha. Vào hiệp tập thì gắt và cao để nghe rõ giữa phòng gym.
   * @param {string} type
   */
  function phaseChange(type) {
    if (type === PHASE.WORK) {
      tone(1175, 0.12, 0, 'square', 0.45);
      tone(1568, 0.22, 0.14, 'square', 0.45);
    } else if (type === PHASE.PREP) {
      tone(784, 0.18, 0, 'sine', 0.42);
    } else {
      tone(523, 0.3, 0, 'sine', 0.5);
    }
  }

  /** Ba nốt đi lên khi xong cả buổi. */
  function finished() {
    tone(784, 0.15, 0, 'sine', 0.5);
    tone(988, 0.15, 0.17, 'sine', 0.5);
    tone(1319, 0.42, 0.34, 'sine', 0.55);
  }

  return { unlock, applySession, tone, countdown, phaseChange, finished };
}
