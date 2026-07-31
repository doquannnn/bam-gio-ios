// @ts-check
/** Màu và nhãn tiếng Việt cho từng pha. Giọng ngắn, không đổi sang tiếng Anh. */

import { PHASE } from './schedule.js';

/**
 * @typedef {{color:string, dim:string, label:string, sub:string}} PhaseTheme
 */

/** @type {Record<string, PhaseTheme>} */
export const THEME = Object.freeze({
  [PHASE.PREP]: {
    color: '#FBBF24',
    dim: 'rgba(251,191,36,0.13)',
    label: 'CHUẨN BỊ',
    sub: 'Sẵn sàng nào!',
  },
  [PHASE.WORK]: {
    color: '#34D399',
    dim: 'rgba(52,211,153,0.13)',
    label: 'TẬP',
    sub: 'Cố lên!',
  },
  [PHASE.REST_SET]: {
    color: '#38BDF8',
    dim: 'rgba(56,189,248,0.13)',
    label: 'NGHỈ',
    sub: 'Nghỉ giữa hiệp',
  },
  [PHASE.REST_REP]: {
    color: '#818CF8',
    dim: 'rgba(129,140,248,0.13)',
    label: 'NGHỈ',
    sub: 'Nghỉ giữa rep',
  },
  done: {
    color: '#34D399',
    dim: 'rgba(52,211,153,0.13)',
    label: 'HOÀN THÀNH',
    sub: '',
  },
});

/** Nhãn ngắn cho dòng "Tiếp theo:". */
export const NEXT_LABEL = Object.freeze({
  [PHASE.PREP]: 'Chuẩn bị',
  [PHASE.WORK]: 'Tập',
  [PHASE.REST_SET]: 'Nghỉ giữa hiệp',
  [PHASE.REST_REP]: 'Nghỉ giữa rep',
});

/**
 * Theme của một pha; `null` hoặc pha lạ đều rơi về theme "tập".
 * @param {{type:string}|null} phase
 * @returns {PhaseTheme}
 */
export function themeOf(phase) {
  if (!phase) return THEME[PHASE.WORK];
  return THEME[phase.type] || THEME[PHASE.WORK];
}

/**
 * Mô tả pha kế tiếp trên dòng "Tiếp theo:".
 * @param {{type:string, rep:number, set:number}|null} phase
 * @returns {string}
 */
export function describeNext(phase) {
  if (!phase) return 'Kết thúc buổi tập';
  if (phase.type === PHASE.WORK) return `Tập · Rep ${phase.rep} · Hiệp ${phase.set}`;
  return NEXT_LABEL[phase.type] || '';
}
