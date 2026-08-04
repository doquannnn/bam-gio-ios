// @ts-check
/**
 * Máy trạng thái của bộ đếm — KHÔNG đụng DOM, KHÔNG tự chạy vòng lặp.
 *
 * Đồng hồ được tiêm vào qua `options.now` nên test có thể tua thời gian tuỳ ý.
 * Vòng lặp vẽ (setInterval) nằm ngoài, ở app.js, và chỉ gọi `sync()`.
 *
 * CÁCH TÍNH GIỜ — đừng đổi:
 * engine không cộng dồn từng tick. Nó giữ `baseMs` (đã tích luỹ) + `startTs`
 * (mốc now() lúc bấm chạy) rồi tính lại elapsed mỗi lần sync. Nhờ vậy khi màn
 * hình tắt hoặc app xuống nền — lúc setInterval bị hệ điều hành throttle —
 * quay lại vẫn đúng giờ.
 */

import { buildSchedule, phaseIndexAt } from './schedule.js';

/** @typedef {import('./schedule.js').Config} Config */
/** @typedef {import('./schedule.js').Phase} Phase */
/** @typedef {import('./schedule.js').Schedule} Schedule */

export const STATUS = Object.freeze({
  READY: 'ready',
  RUNNING: 'running',
  PAUSED: 'paused',
  DONE: 'done',
});

/** Còn bao nhiêu giây thì bắt đầu bíp đếm ngược. */
export const COUNTDOWN_FROM = 3;

/**
 * @typedef {object} EngineSnapshot
 * @property {string} status
 * @property {number} elapsedMs      thời gian đã qua của cả buổi tập
 * @property {number} totalMs
 * @property {number} phaseIndex     -1 nếu lịch rỗng
 * @property {Phase|null} phase      pha đang chạy
 * @property {Phase|null} nextPhase  pha kế tiếp, null nếu đã là cuối
 * @property {number} phaseRemainMs  còn lại của pha hiện tại
 * @property {number} phaseFraction  tỉ lệ còn lại của pha, 0..1
 * @property {number} totalRemainMs
 * @property {number} totalFraction  tỉ lệ đã qua của cả buổi, 0..1
 * @property {Config|null} cfg
 */

/**
 * @param {{now?: () => number}} [options]
 */
export function createEngine(options = {}) {
  const now = options.now || (() => Date.now());

  /** @type {Map<string, Function[]>} */
  const listeners = new Map();

  /** @type {Schedule} */
  let schedule = { phases: [], totalMs: 0, cfg: null };
  let status = STATUS.READY;
  /** ms đã tích luỹ ở những lần chạy trước. */
  let baseMs = 0;
  /** mốc now() của lần chạy hiện tại; chỉ có nghĩa khi status === RUNNING. */
  let startTs = 0;
  let elapsedMs = 0;
  let phaseIndex = -1;
  /** khoá "chỉ số pha:giây còn lại" của tiếng bíp gần nhất, chặn bíp trùng. */
  let lastCountdownKey = '';

  /* ------------------------------ sự kiện ------------------------------ */

  /**
   * Đăng ký lắng nghe. Trả về hàm huỷ đăng ký.
   * Sự kiện: 'change' | 'phase' | 'countdown' | 'done'
   * @param {string} name
   * @param {Function} fn
   * @returns {() => void}
   */
  function on(name, fn) {
    const list = listeners.get(name) || [];
    list.push(fn);
    listeners.set(name, list);
    return () => {
      const cur = listeners.get(name) || [];
      const i = cur.indexOf(fn);
      if (i >= 0) cur.splice(i, 1);
    };
  }

  function emit(name, payload) {
    for (const fn of listeners.get(name) || []) fn(payload);
  }

  /* ------------------------------ nội bộ ------------------------------- */

  /** Thời gian trôi qua theo đồng hồ thực, chưa kẹp biên. */
  function rawElapsed() {
    return status === STATUS.RUNNING ? baseMs + (now() - startTs) : baseMs;
  }

  function phaseAt(i) {
    return i >= 0 && i < schedule.phases.length ? schedule.phases[i] : null;
  }

  /** Đặt phaseIndex mới, bắn 'phase' nếu thực sự đổi. */
  function setPhaseIndex(i, { announce = true } = {}) {
    if (i === phaseIndex) return;
    phaseIndex = i;
    lastCountdownKey = '';
    const p = phaseAt(i);
    if (announce && p) emit('phase', { phase: p, index: i });
  }

  function finish() {
    baseMs = schedule.totalMs;
    elapsedMs = schedule.totalMs;
    status = STATUS.DONE;
    phaseIndex = schedule.phases.length - 1;
    lastCountdownKey = '';
    emit('done', snapshot());
    emit('change', snapshot());
  }

  /* ------------------------------ công khai ---------------------------- */

  /**
   * Nạp cài đặt mới và đưa engine về trạng thái sẵn sàng ở mốc 0.
   * @param {Partial<Config>} cfg
   */
  function load(cfg) {
    schedule = buildSchedule(cfg);
    baseMs = 0;
    startTs = 0;
    elapsedMs = 0;
    phaseIndex = schedule.phases.length ? 0 : -1;
    lastCountdownKey = '';
    status = STATUS.READY;
    emit('change', snapshot());
  }

  /** Chạy từ trạng thái ready hoặc paused. Không làm gì nếu đang chạy/đã xong. */
  function start() {
    if (status === STATUS.RUNNING || status === STATUS.DONE) return;
    if (schedule.phases.length === 0) return;
    const resuming = status === STATUS.PAUSED;
    startTs = now();
    status = STATUS.RUNNING;
    // Bắt đầu mới thì xoá khoá bíp. Tiếp tục giữa chừng thì KHÔNG: giây đang
    // đếm dở đã kêu rồi, xoá khoá là nó kêu thêm lần nữa ⇒ nghe thành 3-2-2-1.
    if (!resuming) lastCountdownKey = '';
    // Bắt đầu mới thì báo pha đầu tiên; tiếp tục sau khi tạm dừng thì không,
    // vì người dùng đang ở giữa pha đó rồi.
    if (!resuming) {
      const p = phaseAt(phaseIndex);
      if (p) emit('phase', { phase: p, index: phaseIndex });
    }
    emit('change', snapshot());
  }

  /** Tạm dừng, chốt lại thời gian đã trôi. */
  function pause() {
    if (status !== STATUS.RUNNING) return;
    const raw = rawElapsed();
    // Bấm dừng đúng khe giữa hai nhịp vẽ, sau khi đã qua vạch đích: coi như xong.
    if (schedule.totalMs > 0 && raw >= schedule.totalMs) {
      finish();
      return;
    }
    baseMs = Math.min(raw, schedule.totalMs);
    elapsedMs = baseMs;
    status = STATUS.PAUSED;
    // Chốt giờ thì phải chốt luôn pha. elapsed vừa nhảy tới mốc đồng hồ thực,
    // còn phaseIndex vẫn là của nhịp vẽ trước — mà sync() lại từ chối chạy khi
    // không RUNNING. Không đặt lại ở đây thì màn hình ĐÓNG BĂNG ở pha cũ suốt
    // lúc tạm dừng: sai nhãn pha, sai màu, sai Rep/Hiệp, số lớn hiện 0.
    setPhaseIndex(phaseIndexAt(schedule, baseMs), { announce: false });
    emit('change', snapshot());
  }

  /** Về mốc 0, trạng thái ready, giữ nguyên lịch tập. */
  function reset() {
    baseMs = 0;
    startTs = 0;
    elapsedMs = 0;
    phaseIndex = schedule.phases.length ? 0 : -1;
    lastCountdownKey = '';
    status = STATUS.READY;
    emit('change', snapshot());
  }

  /** Về mốc 0 rồi chạy lại ngay. */
  function restart() {
    reset();
    start();
  }

  /**
   * Nhảy tới đầu pha kế tiếp. Nếu đang ở pha cuối thì kết thúc buổi tập.
   * Không có tác dụng khi ready hoặc done.
   */
  function skip() {
    if (status !== STATUS.RUNNING && status !== STATUS.PAUSED) return;
    const cur = phaseAt(currentIndex());
    if (!cur) return;

    if (cur.endMs >= schedule.totalMs) {
      finish();
      return;
    }
    baseMs = cur.endMs;
    elapsedMs = cur.endMs;
    startTs = now();
    setPhaseIndex(phaseIndexAt(schedule, cur.endMs));
    emit('change', snapshot());
  }

  /** Chỉ số pha theo đồng hồ thực ngay lúc này. */
  function currentIndex() {
    if (schedule.phases.length === 0) return -1;
    return phaseIndexAt(schedule, Math.min(rawElapsed(), schedule.totalMs));
  }

  /**
   * Đồng bộ lại theo đồng hồ thực và bắn sự kiện.
   * Vòng lặp vẽ gọi hàm này; khi app quay lại từ nền cũng gọi hàm này.
   */
  function sync() {
    if (status !== STATUS.RUNNING) return;

    const raw = rawElapsed();
    if (schedule.totalMs > 0 && raw >= schedule.totalMs) {
      finish();
      return;
    }
    elapsedMs = raw;

    const idx = phaseIndexAt(schedule, raw);
    setPhaseIndex(idx);

    const cur = phaseAt(idx);
    if (cur) {
      const secLeft = Math.ceil((cur.endMs - raw) / 1000);
      if (secLeft >= 1 && secLeft <= COUNTDOWN_FROM) {
        const key = `${idx}:${secLeft}`;
        if (key !== lastCountdownKey) {
          lastCountdownKey = key;
          emit('countdown', { secondsLeft: secLeft, phase: cur, index: idx });
        }
      }
    }
    emit('change', snapshot());
  }

  /**
   * Ảnh chụp trạng thái để view vẽ. Luôn trả object mới, không chia sẻ tham chiếu.
   * @returns {EngineSnapshot}
   */
  function snapshot() {
    const idx = status === STATUS.DONE ? schedule.phases.length - 1 : phaseIndex;
    const phase = phaseAt(idx);
    const e = status === STATUS.DONE ? schedule.totalMs : elapsedMs;
    const phaseRemainMs = phase ? Math.max(0, phase.endMs - e) : 0;
    return {
      status,
      elapsedMs: e,
      totalMs: schedule.totalMs,
      phaseIndex: idx,
      phase,
      nextPhase: phaseAt(idx + 1),
      phaseRemainMs,
      phaseFraction: phase && phase.durMs > 0 ? phaseRemainMs / phase.durMs : 0,
      totalRemainMs: Math.max(0, schedule.totalMs - e),
      totalFraction: schedule.totalMs > 0 ? Math.min(1, e / schedule.totalMs) : 0,
      cfg: schedule.cfg,
    };
  }

  /** Lịch tập hiện tại (chỉ đọc — dùng để vẽ thanh timeline). */
  function getSchedule() {
    return schedule;
  }

  return {
    on,
    load,
    start,
    pause,
    reset,
    restart,
    skip,
    sync,
    snapshot,
    getSchedule,
  };
}
