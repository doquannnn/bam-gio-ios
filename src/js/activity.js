// @ts-check
/**
 * Live Activity — buổi tập được gói lại thành thứ hiển thị được ở NGOÀI màn
 * hình đếm giờ.
 *
 * VÌ SAO CÓ FILE NÀY. iOS 26/27 dựng Live Activity theo đúng một khuôn: một
 * `ContentState` duy nhất, rồi mỗi chỗ hiện một khung khác nhau — compact
 * leading / compact trailing / minimal ở Dynamic Island, khung expanded khi
 * chạm giữ, khung Lock Screen (iOS 27 phóng tới 200% khi vào StandBy), và
 * khung `.small` cho Apple Watch với CarPlay. Cùng một dữ liệu, khác cách cắt.
 *
 * Ta không gọi được ActivityKit từ web (xem live.js), nhưng khuôn đó thì mượn
 * được, và mượn xong app gọn hẳn: engine bắn ra snapshot, file này cắt sẵn
 * từng mẩu chữ, view chỉ việc dán vào chỗ trống. Không có view nào phải tự
 * nghĩ ra chuỗi hiển thị nữa.
 *
 * HÀM THUẦN — không DOM, không Date.now(), không đọc kho cài đặt. Vì thế
 * tests/activity.test.mjs kiểm được từng khung mà không cần trình duyệt.
 */

import { STATUS, COUNTDOWN_FROM } from './engine.js';
import { PHASE } from './schedule.js';
import { fmt, fmtRemainMs } from './format.js';
import { THEME, themeOf, describeNext, describeRepSet, countedPhase } from './theme.js';

/**
 * Nhãn ngắn cho khung compact leading của đảo — chỗ này hẹp nhất, chỉ vừa
 * đúng vài ký tự.
 */
export const SHORT_LABEL = Object.freeze({
  [PHASE.PREP]: 'Sẵn sàng',
  [PHASE.WORK]: 'Tập',
  [PHASE.REST_SET]: 'Nghỉ hiệp',
  [PHASE.REST_REP]: 'Nghỉ rep',
});

/**
 * Trạng thái này có đáng giữ lại và hiện ra ngoài không.
 *
 * NGUỒN SỰ THẬT DUY NHẤT cho câu hỏi đó. app.js dựa vào đúng hàm này để quyết
 * định rời màn hình đếm giờ có được phép xoá buổi tập hay không; thẻ Live
 * Activity cũng dựa vào nó để quyết định hiện hay ẩn. Hai chỗ mà lệch nhau là
 * ra cảnh buổi tập bị xoá trong khi thẻ vẫn đang hiện — hoặc ngược lại.
 *
 * READY là trạng thái duy nhất không có gì để giữ: chưa bấm gì, hoặc vừa bị
 * đặt lại về mốc 0.
 *
 * @param {string} status
 * @returns {boolean}
 */
export function isLiveStatus(status) {
  return (
    status === STATUS.RUNNING || status === STATUS.PAUSED || status === STATUS.DONE
  );
}

/**
 * @typedef {object} Activity
 * @property {boolean} live       có buổi tập nào đáng hiện ra ngoài không
 * @property {string} status      STATUS.* của engine
 * @property {string} kind        loại pha, hoặc 'done' khi xong
 * @property {boolean} paused
 * @property {boolean} done
 * @property {boolean} urgent     đang trong 3 giây cuối của pha
 * @property {string} color       màu chủ đạo của pha
 * @property {string} dim         bản mờ của màu đó, dùng làm nền
 * @property {string} title       'TẬP' · 'NGHỈ' · 'HOÀN THÀNH'
 * @property {string} short       'Tập' · 'Nghỉ hiệp' — bản ngắn cho chỗ hẹp
 * @property {string} subtitle    'Cố lên!' · 'Nghỉ giữa hiệp'
 * @property {string} counter     '0:24' — đồng hồ của pha, luôn có dấu hai chấm
 * @property {string} minimal     '24' — bản ngắn nhất, cho khung minimal
 * @property {string} repset      'Rep 2/3 · Hiệp 3/4'
 * @property {string} repsetShort '2/3 · 3/4' — cho ô hẹp đã có nhãn riêng ở trên
 * @property {string} next        'Nghỉ giữa hiệp' — mô tả pha kế tiếp
 * @property {string} nextShort   'Tập' — bản một hai từ, cho ô hẹp
 * @property {string} sessionLeft '12:30' — còn lại của CẢ buổi
 * @property {string} sessionDone '3:10' — đã qua của cả buổi
 * @property {number} progress    0..1 phần ĐÃ QUA của pha (thanh chạy đầy dần)
 * @property {number} sessionProgress 0..1 phần đã qua của cả buổi
 */

/**
 * Cắt snapshot của engine thành các khung hiển thị.
 *
 * Nhận cả `null` (chưa nạp lịch) để chỗ gọi khỏi phải tự canh — trả về một
 * activity "chết" với `live: false`.
 *
 * @param {import('./engine.js').EngineSnapshot|null} snap
 * @returns {Activity}
 */
export function buildActivity(snap) {
  if (!snap) return deadActivity();

  const done = snap.status === STATUS.DONE;
  const paused = snap.status === STATUS.PAUSED;
  const theme = done ? THEME.done : themeOf(snap.phase);
  const kind = done ? 'done' : snap.phase ? snap.phase.type : PHASE.WORK;

  // Giây còn lại làm tròn LÊN, khớp với con số lớn giữa vòng tròn: còn 0,2s
  // thì cả hai chỗ vẫn phải hiện 1.
  const secLeft = Math.ceil(Math.max(0, snap.phaseRemainMs) / 1000);
  const urgent =
    snap.status === STATUS.RUNNING && secLeft >= 1 && secLeft <= COUNTDOWN_FROM;

  return {
    live: isLiveStatus(snap.status),
    status: snap.status,
    kind,
    paused,
    done,
    urgent,
    color: theme.color,
    dim: theme.dim,
    title: theme.label,
    short: done ? 'Xong' : SHORT_LABEL[kind] || theme.label,
    subtitle: done ? summarize(snap) : theme.sub || '',
    counter: done ? fmt(snap.totalMs / 1000) : fmtRemainMs(snap.phaseRemainMs),
    minimal: done ? '✓' : secLeft < 60 ? String(secLeft) : fmt(secLeft),
    repset: done ? '' : describeRepSet(snap.phase, snap.nextPhase, snap.cfg),
    repsetShort: done ? '' : shortRepSet(snap.phase, snap.nextPhase, snap.cfg),
    next: done ? '' : describeNext(snap.nextPhase),
    nextShort: done ? '' : shortNext(snap.nextPhase),
    sessionLeft: fmtRemainMs(snap.totalRemainMs),
    sessionDone: fmt(snap.elapsedMs / 1000),
    // engine trả `phaseFraction` là phần CÒN LẠI (vòng tròn vơi dần). Thanh
    // của Live Activity thì đầy dần như ProgressView của iOS, nên lật lại.
    progress: done ? 1 : clamp01(1 - snap.phaseFraction),
    sessionProgress: done ? 1 : clamp01(snap.totalFraction),
  };
}

/**
 * Activity rỗng — dùng khi chưa có lịch tập nào. Vẫn đủ mọi khoá để view
 * không phải kiểm tra null ở từng chỗ.
 * @returns {Activity}
 */
export function deadActivity() {
  const theme = THEME[PHASE.WORK];
  return {
    live: false,
    status: STATUS.READY,
    kind: PHASE.WORK,
    paused: false,
    done: false,
    urgent: false,
    color: theme.color,
    dim: theme.dim,
    title: theme.label,
    short: SHORT_LABEL[PHASE.WORK],
    subtitle: '',
    counter: '0:00',
    minimal: '0',
    repset: '',
    repsetShort: '',
    next: '',
    nextShort: '',
    sessionLeft: '0:00',
    sessionDone: '0:00',
    progress: 0,
    sessionProgress: 0,
  };
}

/**
 * Chữ ký của những gì NHÌN THẤY được. Vòng vẽ chạy 10 lần/giây nhưng chữ chỉ
 * đổi mỗi giây, nên view so chữ ký trước rồi mới đụng vào DOM.
 *
 * Cố tình BỎ `progress` ra ngoài: thanh tiến độ phải chạy mượt từng nhịp, và
 * ghi một thuộc tính `width` thì rẻ hơn nhiều so với việc dựng lại chữ.
 *
 * @param {Activity} a
 * @returns {string}
 */
export function activityKey(a) {
  return [
    a.live ? '1' : '0',
    a.status,
    a.kind,
    a.paused ? 'p' : '-',
    a.urgent ? 'u' : '-',
    a.counter,
    a.repset,
    a.next,
    a.sessionLeft,
  ].join('|');
}

/**
 * '2/3 · 3/4' — bỏ hai chữ "Rep" và "Hiệp" vì khung expanded của thẻ đã có
 * nhãn "REP · HIỆP" ngay bên trên rồi. Trên iPhone hẹp, bản đầy đủ bị cắt cụt
 * thành "Rep 1/3 · Hiệp…", mất đúng con số cần đọc.
 *
 * Con số lấy qua countedPhase() của theme.js chứ không tự tính lại: luật "pha
 * nghỉ thì đếm theo hiệp SẮP tới" chỉ được phép nằm ở một chỗ.
 *
 * @param {{type:string, rep:number, set:number}|null} phase
 * @param {{type:string, rep:number, set:number}|null} nextPhase
 * @param {{reps:number, sets:number}|null} cfg
 * @returns {string}
 */
function shortRepSet(phase, nextPhase, cfg) {
  const p = countedPhase(phase, nextPhase);
  if (!p || !cfg) return '';
  return `${p.rep}/${cfg.reps} · ${p.set}/${cfg.sets}`;
}

/**
 * Pha kế tiếp gói trong một hai từ. Bản đầy đủ ("Tập · Rep 1 · Hiệp 1") lặp
 * lại đúng con số đã có ở ô ngay bên cạnh, mà lại dài gấp ba.
 *
 * @param {{type:string}|null} phase
 * @returns {string}
 */
function shortNext(phase) {
  if (!phase) return 'Kết thúc';
  return SHORT_LABEL[phase.type] || '';
}

/**
 * Câu tổng kết lúc xong buổi tập: "12 hiệp · 8:30".
 * @param {import('./engine.js').EngineSnapshot} snap
 * @returns {string}
 */
function summarize(snap) {
  const cfg = snap.cfg;
  const sets = cfg ? cfg.reps * cfg.sets : 0;
  return `${sets} hiệp · ${fmt(snap.totalMs / 1000)}`;
}

/**
 * @param {number} v
 * @returns {number}
 */
function clamp01(v) {
  if (!Number.isFinite(v)) return 0;
  return v < 0 ? 0 : v > 1 ? 1 : v;
}
