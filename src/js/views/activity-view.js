// @ts-check
/**
 * Thẻ Live Activity trong app — cái đảo nhỏ nằm trên đầu màn hình cài đặt khi
 * buổi tập vẫn đang chạy ở đâu đó.
 *
 * VÌ SAO CẦN. Trước đây bấm "Cài đặt" giữa buổi tập là mất trắng buổi tập:
 * engine bị reset ngay lúc rời màn hình. Muốn xem lại mình đặt bao nhiêu giây
 * nghỉ thôi cũng phải bắt đầu lại từ đầu. Đó chính là bài toán mà Live Activity
 * của iOS sinh ra để giải: việc đang diễn ra thì phải sống tiếp và nhìn thấy
 * được kể cả khi ta không đứng ở màn hình của nó.
 *
 * BA KHUNG, mượn đúng cách iOS 26/27 chia:
 *
 *   compact   thanh pill luôn hiện: chấm màu pha · tên pha · đồng hồ · thanh
 *             tiến độ mảnh. Đây là khung 90% thời gian người ta nhìn.
 *   expanded  chạm vào pill thì mở ra: rep/hiệp, pha kế tiếp, còn lại cả buổi,
 *             và cụm nút tạm dừng / bỏ qua / mở / kết thúc. Tương ứng vùng
 *             leading–trailing–center–bottom của khung expanded bên iOS.
 *   minimal   khi hẹp (xoay ngang, màn nhỏ) thì bỏ chữ, chỉ còn chấm màu và
 *             con số. iOS 27 làm y hệt cho Dynamic Island lúc xoay ngang, chỗ
 *             đó gọi là `isDynamicIslandLimitedInWidth`; bên này là media
 *             query trong styles.css.
 *
 * View KHÔNG giữ state buổi tập — mọi thứ đọc lại từ engine qua activity.js.
 */

import { byId, show, setText } from '../dom.js';
import { ICON } from '../icons.js';
import { buildActivity, activityKey } from '../activity.js';
import { STATUS } from '../engine.js';

/**
 * @param {object} deps
 * @param {ReturnType<import('../engine.js').createEngine>} deps.engine
 * @param {() => boolean} deps.canShow   màn hình hiện tại có chỗ cho thẻ không
 * @param {object} deps.actions
 * @param {() => void} deps.actions.onPlay
 * @param {() => void} deps.actions.onPause
 * @param {() => void} deps.actions.onSkip
 * @param {() => void} deps.actions.onOpen
 * @param {() => void} deps.actions.onEnd
 */
export function createActivityView(deps) {
  const { engine, canShow, actions } = deps;

  let expanded = false;
  let lastKey = '';
  let lastButtons = '';
  let lastColor = '';

  const SHELL = `
    <div class="act-card" id="actCard">
      <button class="act-pill" id="actPill" aria-expanded="false">
        <span class="act-dot" id="actDot"></span>
        <span class="act-lead">
          <b id="actTitle"></b>
          <i id="actSub"></i>
        </span>
        <span class="act-count tnum" id="actCount"></span>
        <span class="act-chev" id="actChev"></span>
      </button>
      <div class="act-rail"><i id="actRail"></i></div>
      <div class="act-exp hidden" id="actExp">
        <div class="act-grid">
          <div><span>Rep · Hiệp</span><b id="actRepset">—</b></div>
          <div><span>Tiếp theo</span><b id="actNext">—</b></div>
          <div><span>Còn lại</span><b class="tnum" id="actLeft">—</b></div>
        </div>
        <div class="act-btns" id="actBtns"></div>
      </div>
    </div>`;

  function mount() {
    const root = byId('activity');
    root.innerHTML = SHELL;
    byId('actChev').innerHTML = ICON.chevronDown(16);
    byId('actPill').onclick = toggle;
  }

  function toggle() {
    expanded = !expanded;
    applyExpanded();
  }

  function applyExpanded() {
    show(byId('actExp'), expanded);
    byId('actPill').setAttribute('aria-expanded', expanded ? 'true' : 'false');
    byId('actChev').style.transform = expanded ? 'rotate(180deg)' : 'none';
  }

  /**
   * Cụm nút của khung expanded. Dựng lại tốn kém nên khoá theo trạng thái —
   * đang chạy và đang tạm dừng khác nhau đúng một nút.
   * @param {import('../activity.js').Activity} a
   */
  function renderButtons(a) {
    if (a.status === lastButtons) return;
    lastButtons = a.status;
    const box = byId('actBtns');

    if (a.done) {
      box.innerHTML =
        `<button class="act-btn act-btn-go" id="actOpen">${ICON.openUp(17)}<span>Xem kết quả</span></button>` +
        `<button class="act-btn" id="actEnd">${ICON.stop(15)}<span>Xong</span></button>`;
      byId('actOpen').onclick = actions.onOpen;
      byId('actEnd').onclick = actions.onEnd;
      return;
    }

    const running = a.status === STATUS.RUNNING;
    box.innerHTML =
      `<button class="act-btn" id="actMain">${running ? ICON.pause(15) : ICON.play(15)}` +
      `<span>${running ? 'Tạm dừng' : 'Tiếp tục'}</span></button>` +
      `<button class="act-btn" id="actSkip">${ICON.skip(15)}<span>Bỏ qua</span></button>` +
      `<button class="act-btn act-btn-go" id="actOpen">${ICON.openUp(17)}<span>Mở</span></button>` +
      `<button class="act-btn" id="actEnd">${ICON.stop(15)}<span>Kết thúc</span></button>`;
    byId('actMain').onclick = running ? actions.onPause : actions.onPlay;
    byId('actSkip').onclick = actions.onSkip;
    byId('actOpen').onclick = actions.onOpen;
    byId('actEnd').onclick = actions.onEnd;
  }

  /**
   * Vẽ lại thẻ. Gọi mỗi nhịp của vòng vẽ, nên phần chữ chỉ đụng vào DOM khi
   * chữ ký đổi; riêng thanh tiến độ thì ghi mỗi nhịp cho nó chạy mượt.
   * @returns {import('../activity.js').Activity}
   */
  function render() {
    const a = buildActivity(engine.snapshot());
    const root = byId('activity');
    const visible = a.live && canShow();
    show(root, visible);

    if (!visible) {
      // Lần sau hiện lại thì dựng lại từ đầu, và luôn mở ra ở dạng thu gọn.
      lastKey = '';
      lastButtons = '';
      if (expanded) {
        expanded = false;
        applyExpanded();
      }
      return a;
    }

    byId('actRail').style.width = a.progress * 100 + '%';

    const key = activityKey(a);
    if (key === lastKey) return a;
    lastKey = key;

    if (a.color !== lastColor) {
      lastColor = a.color;
      byId('actCard').style.setProperty('--act', a.color);
      byId('actCard').style.setProperty('--act-dim', a.dim);
    }

    byId('actCard').classList.toggle('urgent', a.urgent);
    byId('actCard').classList.toggle('paused', a.paused);

    setText(byId('actTitle'), a.paused ? 'TẠM DỪNG' : a.title);
    setText(byId('actSub'), a.paused ? a.title : a.repset || a.subtitle);
    setText(byId('actCount'), a.counter);
    // Vùng expanded dùng bản RÚT GỌN: mỗi ô đã có nhãn riêng ở trên, và trên
    // iPhone hẹp bản đầy đủ bị cắt mất đúng phần con số.
    setText(byId('actRepset'), a.repsetShort || '—');
    setText(byId('actNext'), a.nextShort || '—');
    setText(byId('actLeft'), a.sessionLeft);
    byId('actPill').setAttribute(
      'aria-label',
      `${a.title}, còn ${a.counter}. Chạm để xem thêm.`
    );

    renderButtons(a);
    return a;
  }

  /** Buộc dựng lại ở lần vẽ kế tiếp (đổi màn hình, đổi buổi tập). */
  function invalidate() {
    lastKey = '';
    lastButtons = '';
    lastColor = '';
  }

  return { mount, render, invalidate, isExpanded: () => expanded };
}
