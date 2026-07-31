// @ts-check
/**
 * Tiếng bíp bằng Web Audio — không có file âm thanh nào phải tải về.
 *
 * HAI CÁI BẪY TRÊN iOS, đừng gỡ:
 *  1. AudioContext phải được tạo/resume TRONG một cử chỉ chạm, nếu không iOS
 *     chặn thẳng. Vì thế `unlock()` được gọi ở mọi nút bấm phát ra tiếng.
 *  2. navigator.audioSession.type = 'playback' để beep vẫn kêu khi iPhone gạt
 *     công tắc Silent. Chỉ Safari có, nên phải bọc try/catch.
 */

import { PHASE } from './schedule.js';

/**
 * @param {{isMuted: () => boolean, win?: any}} deps
 */
export function createAudio(deps) {
  const isMuted = deps.isMuted;
  const win = deps.win || (typeof window !== 'undefined' ? window : null);

  /** @type {AudioContext|null} */
  let ctx = null;

  /**
   * Tạo hoặc đánh thức AudioContext. Trả null nếu trình duyệt không cho.
   * @returns {AudioContext|null}
   */
  function unlock() {
    if (!win) return null;
    try {
      const navRef = win.navigator;
      if (navRef && 'audioSession' in navRef) {
        try {
          navRef.audioSession.type = 'playback';
        } catch {
          /* chỉ Safari mới có, các trình duyệt khác bỏ qua */
        }
      }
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

  return { unlock, tone, countdown, phaseChange, finished };
}
