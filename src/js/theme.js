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

/**
 * Dòng "Rep x/y · Hiệp a/b" dưới số lớn — luôn là hiệp người tập ĐANG làm hoặc
 * SẮP làm.
 *
 * Trong mô hình lịch tập, pha nghỉ mang số hiệp của hiệp VỪA XONG còn pha chuẩn
 * bị mang số hiệp SẮP TỚI: cùng chuỗi "Hiệp 1/4" mà hai nghĩa ngược nhau. Trên
 * màn hình thì phải nhất quán — nếu không, lúc nghỉ giữa hiệp 1 và hiệp 2 sẽ
 * hiện "Hiệp 1/4" trong khi dòng ngay dưới ghi "Tiếp theo: Tập · Hiệp 2".
 *
 * Sau mỗi pha nghỉ/chuẩn bị luôn có một pha tập (lịch tập kết thúc bằng pha
 * tập), nên `nextPhase` chính là chỗ lấy số đúng.
 *
 * @param {{type:string, rep:number, set:number}|null} phase
 * @param {{type:string, rep:number, set:number}|null} nextPhase
 * @param {{reps:number, sets:number}|null} cfg
 * @returns {string}
 */
export function describeRepSet(phase, nextPhase, cfg) {
  const p = countedPhase(phase, nextPhase);
  if (!p || !cfg) return '';
  return `Rep ${p.rep}/${cfg.reps} · Hiệp ${p.set}/${cfg.sets}`;
}

/**
 * Pha mang con số rep/hiệp đáng hiện lên màn hình — xem lời giải thích dài ở
 * describeRepSet ngay trên.
 *
 * Tách ra thành hàm riêng vì có hơn một chỗ cần đúng con số ấy (thẻ Live
 * Activity hiện bản rút gọn "1/3 · 2/4" cho vừa khung hẹp). Chép luật này ra
 * chỗ thứ hai là sớm muộn hai chỗ lệch nhau — đúng cái bẫy mà lời chú thích
 * kia sinh ra để cảnh báo.
 *
 * @param {{type:string, rep:number, set:number}|null} phase
 * @param {{type:string, rep:number, set:number}|null} nextPhase
 * @returns {{type:string, rep:number, set:number}|null}
 */
export function countedPhase(phase, nextPhase) {
  if (!phase) return null;
  return phase.type === PHASE.WORK ? phase : nextPhase || phase;
}
