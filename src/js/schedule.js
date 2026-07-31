// @ts-check
/**
 * Mô hình buổi tập — hàm thuần, không DOM, không Date.now().
 *
 * Cấu trúc lồng nhau:
 *   chuẩn bị → rep { hiệp → nghỉ hiệp … } → nghỉ rep → rep tiếp theo
 *
 * QUY ƯỚC: mọi mốc thời gian trong file này là MILI GIÂY. Cài đặt của người dùng
 * nhập theo giây, việc quy đổi xảy ra đúng một lần trong buildSchedule().
 */

import { clamp } from './format.js';

/** Các loại pha trong một buổi tập. */
export const PHASE = Object.freeze({
  PREP: 'prep',
  WORK: 'work',
  REST_SET: 'restSet',
  REST_REP: 'restRep',
});

/** Cài đặt mặc định (giây, trừ reps/sets là số đếm). */
export const DEFAULTS = Object.freeze({
  reps: 3,
  sets: 4,
  work: 30,
  restSet: 15,
  restRep: 60,
  prep: 10,
});

/** Biên hợp lệ của từng cài đặt. */
export const LIMITS = Object.freeze({
  reps: { min: 1, max: 99 },
  sets: { min: 1, max: 99 },
  work: { min: 1, max: 3599 },
  restSet: { min: 0, max: 3599 },
  restRep: { min: 0, max: 3599 },
  prep: { min: 0, max: 300 },
});

/**
 * @typedef {{reps:number, sets:number, work:number, restSet:number, restRep:number, prep:number}} Config
 * @typedef {{type:string, rep:number, set:number, durMs:number, startMs:number, endMs:number}} Phase
 * @typedef {{phases:Phase[], totalMs:number, cfg:Config}} Schedule
 */

/**
 * Ép một object bất kỳ về Config hợp lệ: thiếu khoá thì lấy mặc định,
 * ngoài biên thì kẹp lại. Không bao giờ ném lỗi.
 * @param {Partial<Config>|null|undefined} raw
 * @returns {Config}
 */
export function sanitizeConfig(raw) {
  const out = /** @type {Config} */ ({ ...DEFAULTS });
  if (!raw || typeof raw !== 'object') return out;
  for (const key of /** @type {(keyof Config)[]} */ (Object.keys(LIMITS))) {
    const v = raw[key];
    if (typeof v === 'number' && Number.isFinite(v)) {
      out[key] = clamp(Math.round(v), LIMITS[key].min, LIMITS[key].max);
    }
  }
  return out;
}

/**
 * Dựng danh sách pha theo thứ tự thời gian.
 * Pha có thời lượng 0 (vd. không nghỉ) bị bỏ hẳn, không tạo pha rỗng.
 * @param {Partial<Config>} rawCfg
 * @returns {Schedule}
 */
export function buildSchedule(rawCfg) {
  const cfg = sanitizeConfig(rawCfg);
  /** @type {Phase[]} */
  const phases = [];
  let cursor = 0;

  const push = (type, seconds, rep, set) => {
    if (!(seconds > 0)) return;
    const durMs = Math.round(seconds * 1000);
    phases.push({ type, rep, set, durMs, startMs: cursor, endMs: cursor + durMs });
    cursor += durMs;
  };

  push(PHASE.PREP, cfg.prep, 1, 1);
  for (let r = 1; r <= cfg.reps; r++) {
    for (let s = 1; s <= cfg.sets; s++) {
      push(PHASE.WORK, cfg.work, r, s);
      if (s < cfg.sets) push(PHASE.REST_SET, cfg.restSet, r, s);
    }
    if (r < cfg.reps) push(PHASE.REST_REP, cfg.restRep, r, cfg.sets);
  }

  return { phases, totalMs: cursor, cfg };
}

/**
 * Chỉ số pha đang chứa mốc `elapsedMs` (tìm nhị phân).
 * Quá cuối buổi tập thì trả về pha cuối cùng; lịch rỗng trả -1.
 * @param {Schedule} schedule
 * @param {number} elapsedMs
 * @returns {number}
 */
export function phaseIndexAt(schedule, elapsedMs) {
  const ph = schedule.phases;
  if (ph.length === 0) return -1;
  const t = Math.max(0, elapsedMs);
  if (t >= schedule.totalMs) return ph.length - 1;

  let lo = 0;
  let hi = ph.length - 1;
  while (lo < hi) {
    const mid = (lo + hi) >> 1;
    if (t < ph[mid].endMs) hi = mid;
    else lo = mid + 1;
  }
  return lo;
}

/**
 * Tổng số hiệp trong buổi tập.
 * @param {Config} cfg
 * @returns {number}
 */
export function totalSets(cfg) {
  return cfg.reps * cfg.sets;
}

/**
 * Câu mô tả cấu trúc buổi tập hiện lên màn hình cài đặt.
 * @param {Config} cfg
 * @returns {string}
 */
export function describeStructure(cfg) {
  const restSetPart =
    cfg.sets > 1 && cfg.restSet > 0 ? `, nghỉ ${cfg.restSet}s giữa các hiệp` : '';
  const restRepPart =
    cfg.reps > 1 && cfg.restRep > 0
      ? ` Hết một rep nghỉ ${cfg.restRep}s rồi sang rep tiếp theo.`
      : '';
  return `Mỗi rep gồm ${cfg.sets} hiệp × ${cfg.work}s${restSetPart}.${restRepPart}`;
}
