// @ts-check
/**
 * Màn hình đếm giờ: vòng tròn tiến độ, số lớn, nút điều khiển, thanh tổng.
 *
 * View này KHÔNG giữ state buổi tập — nó chỉ vẽ lại từ snapshot của engine.
 * Vẽ chạy 10 lần/giây nên mọi thứ ở đây phải rẻ: đổi thuộc tính có sẵn, tuyệt
 * đối không dựng lại DOM trừ khi trạng thái thật sự đổi.
 */

import { byId, setText, show } from '../dom.js';
import { ICON } from '../icons.js';
import { fmtElapsedMs, fmtRemainMs, fmt } from '../format.js';
import { STATUS } from '../engine.js';
import { THEME, themeOf, describeNext, describeRepSet } from '../theme.js';
import { totalSets } from '../schedule.js';
import { paintTimeline } from './timeline.js';

/** Bán kính vòng tròn trong SVG (khớp với thuộc tính r trong index.html). */
const RING_RADIUS = 136;
const RING_CIRCUMFERENCE = 2 * Math.PI * RING_RADIUS;


/**
 * @param {object} deps
 * @param {ReturnType<import('../engine.js').createEngine>} deps.engine
 * @param {object} deps.actions
 * @param {() => void} deps.actions.onPlay
 * @param {() => void} deps.actions.onPause
 * @param {() => void} deps.actions.onReset
 * @param {() => void} deps.actions.onSkip
 * @param {() => void} deps.actions.onRestart
 * @param {() => void} deps.actions.onBack
 */
export function createTimerView(deps) {
  const { engine, actions } = deps;

  let lastControlsKey = '';
  let lastPopKey = '';
  let lastThemeColor = '';
  /** Lịch tập đã vẽ lên thanh timeline — so bằng tham chiếu, rẻ như so con trỏ. */
  let paintedSchedule = null;

  function mount() {
    byId('backBtn').innerHTML = ICON.chevronLeft(18) + '<span>Cài đặt</span>';
    byId('backBtn').onclick = actions.onBack;
    // Chu vi vòng tròn là hằng số — đặt một lần, đừng ghi lại 10 lần/giây.
    byId('ring').setAttribute('stroke-dasharray', String(RING_CIRCUMFERENCE));
  }

  /** Dựng lại cụm nút. Chỉ gọi khi trạng thái đổi, không gọi mỗi tick. */
  function renderControls(snap) {
    const key = `${snap.status}|${snap.elapsedMs === 0}`;
    if (key === lastControlsKey) return;
    lastControlsKey = key;

    const box = byId('controls');

    if (snap.status === STATUS.DONE) {
      box.innerHTML = `
        <div class="row" style="gap:12px">
          <button class="done-btn" id="againBtn"
            style="background:${THEME.done.color};color:#052E1B;box-shadow:0 8px 30px ${THEME.done.color}44">Tập lại</button>
          <button class="done-btn" id="cfgBtn"
            style="background:var(--btn);border:1px solid var(--btn-bd);color:var(--fg2)">Cài đặt</button>
        </div>`;
      byId('againBtn').onclick = actions.onRestart;
      byId('cfgBtn').onclick = actions.onBack;
      return;
    }

    const label =
      snap.status === STATUS.RUNNING
        ? 'Tạm dừng'
        : snap.status === STATUS.PAUSED
          ? 'Tiếp tục'
          : 'Bắt đầu';

    box.innerHTML = `
      <div class="row" style="justify-content:center;align-items:flex-start;gap:28px">
        <div class="ctrl">
          <button class="icon-btn b56" id="resetBtn" aria-label="Đặt lại">${ICON.reset(22)}</button>
          <span>Đặt lại</span>
        </div>
        <div class="ctrl">
          <button id="mainBtn" aria-label="${label}"></button>
          <span>${label}</span>
        </div>
        <div class="ctrl">
          <button class="icon-btn b56" id="skipBtn" aria-label="Bỏ qua">${ICON.skip(22)}</button>
          <span>Bỏ qua</span>
        </div>
      </div>`;

    byId('resetBtn').disabled = snap.status === STATUS.READY && snap.elapsedMs === 0;
    byId('skipBtn').disabled = snap.status === STATUS.READY;
    byId('resetBtn').onclick = actions.onReset;
    byId('skipBtn').onclick = actions.onSkip;
    byId('mainBtn').onclick =
      snap.status === STATUS.RUNNING ? actions.onPause : actions.onPlay;
  }

  function renderMainButton(snap, theme) {
    const btn = byId('mainBtn');
    if (!btn) return;
    btn.style.background = theme.color;
    btn.style.boxShadow = `0 10px 36px ${theme.color}55`;
    // Chỉ dựng lại icon khi nó thật sự đổi. Trước đây gán innerHTML mỗi tick,
    // tức là phân tích lại SVG 10 lần/giây suốt cả buổi tập — đốt pin vô ích.
    // Dấu vết nằm trên chính thẻ nút, nên renderControls dựng nút mới là tự vẽ lại.
    const want = snap.status === STATUS.RUNNING ? 'pause' : 'play';
    if (btn.dataset.icon === want) return;
    btn.dataset.icon = want;
    btn.innerHTML =
      want === 'pause'
        ? ICON.pause(34)
        : // Tam giác play lệch tâm về trái, đẩy ra 4px cho cân trong hình tròn.
          `<span style="margin-left:4px;display:flex">${ICON.play(34)}</span>`;
  }

  /** Phần giữa vòng tròn — hai chế độ: đang chạy và đã hoàn thành. */
  function renderRingText(snap, theme) {
    const box = byId('ringTxt');

    if (snap.status === STATUS.DONE) {
      if (box.dataset.mode !== 'done') {
        box.dataset.mode = 'done';
        const cfg = snap.cfg;
        box.innerHTML = `
          <div class="ring-badge" style="color:${THEME.done.color}">${ICON.trophy(44)}</div>
          <div class="done-title">HOÀN THÀNH!</div>
          <div class="done-sub">${cfg ? totalSets(cfg) : 0} hiệp · ${fmt(snap.totalMs / 1000)}</div>`;
      }
      return;
    }

    if (box.dataset.mode !== 'run') {
      box.dataset.mode = 'run';
      box.innerHTML =
        '<div id="phaseLabel"></div><div id="phaseSub"></div><div id="big"></div><div id="repset"></div>';
    }

    const secondsLeft = Math.ceil(snap.phaseRemainMs / 1000);
    const pulsing = snap.status === STATUS.RUNNING && secondsLeft >= 1 && secondsLeft <= 3;

    const phaseLabel = byId('phaseLabel');
    setText(phaseLabel, theme.label);
    phaseLabel.style.color = theme.color;
    setText(byId('phaseSub'), theme.sub || '');

    const big = byId('big');
    const withMinutes = secondsLeft >= 60;
    // Cỡ chữ do CSS quyết định, ở đây chỉ bật cờ. Gán style nội tuyến là chặn
    // luôn media query xoay ngang — bố cục StandBy cần chữ to hơn nhiều.
    const wide = withMinutes ? '1' : '0';
    if (big.dataset.wide !== wide) big.dataset.wide = wide;
    big.style.color = pulsing ? theme.color : '#FAFAFA';
    setText(big, withMinutes ? fmt(secondsLeft) : String(secondsLeft));

    // Nảy một cái mỗi giây trong 3 giây cuối. Khoá theo pha+giây để không nảy lại.
    const popKey = pulsing ? `${snap.phaseIndex}-${secondsLeft}` : 'static';
    if (popKey !== lastPopKey) {
      lastPopKey = popKey;
      big.classList.remove('pop');
      if (pulsing) {
        void big.offsetWidth; // ép reflow để animation chạy lại
        big.classList.add('pop');
      }
    }

    setText(byId('repset'), describeRepSet(snap.phase, snap.nextPhase, snap.cfg));
  }

  /** Vẽ lại toàn bộ màn hình từ snapshot. Gọi mỗi tick. */
  function render() {
    const snap = engine.snapshot();
    const theme = snap.status === STATUS.DONE ? THEME.done : themeOf(snap.phase);

    const ring = byId('ring');
    ring.setAttribute(
      'stroke-dashoffset',
      String(RING_CIRCUMFERENCE * (1 - (snap.status === STATUS.DONE ? 1 : snap.phaseFraction)))
    );
    // Màu chỉ đổi khi sang pha khác — đừng ghi lại mỗi tick.
    if (theme.color !== lastThemeColor) {
      lastThemeColor = theme.color;
      ring.setAttribute('stroke', theme.color);
      ring.style.filter = `drop-shadow(0 0 12px ${theme.color}66)`;
      byId('glow').style.background =
        `radial-gradient(560px 380px at 50% 8%, ${theme.dim}, transparent 70%)`;
    }

    // Thanh pha — CSS giấu nó khi màn hình dựng dọc, nhưng cứ ghi đều tay:
    // đúng một thuộc tính, rẻ hơn nhiều so với việc đi hỏi trạng thái hiển thị.
    const phaseDone = snap.status === STATUS.DONE ? 1 : 1 - snap.phaseFraction;
    const rail = byId('phaseRail');
    rail.style.color = theme.color;
    rail.firstElementChild.style.width = Math.max(0, Math.min(1, phaseDone)) * 100 + '%';

    renderRunTimeline();
    renderRingText(snap, theme);

    const nextLine = byId('nextLine');
    show(nextLine, snap.status !== STATUS.DONE);
    setText(
      nextLine,
      snap.status === STATUS.READY
        ? 'Nhấn nút ▶ để bắt đầu'
        : 'Tiếp theo: ' + describeNext(snap.nextPhase)
    );

    setText(byId('elapsedTxt'), 'Đã qua ' + fmtElapsedMs(snap.elapsedMs));
    setText(byId('remainTxt'), 'Còn lại ' + fmtRemainMs(snap.totalRemainMs));
    byId('tlRun').querySelector('.tl-mask').style.width = (1 - snap.totalFraction) * 100 + '%';

    renderControls(snap);
    renderMainButton(snap, theme);
  }

  /**
   * Tô các khúc màu cho thanh timeline của màn hình chạy — cùng bảng màu với
   * bản xem trước ở màn cài đặt. Chỉ vẽ khi lịch tập đổi (so tham chiếu), vì
   * paintTimeline phải dựng chữ ký từ toàn bộ danh sách pha.
   */
  function renderRunTimeline() {
    const schedule = engine.getSchedule();
    if (schedule === paintedSchedule) return;
    paintedSchedule = schedule;
    paintTimeline(byId('tlRun'), schedule.phases);
  }

  /** Vẽ nhãn trạng thái giữ màn hình sáng ở góc trên phải. */
  function renderWakeBadge({ visible, active }) {
    const pill = byId('wakePill');
    show(pill, visible);
    if (!visible) return;
    pill.className = 'wake-pill ' + (active ? 'on' : 'off');
    pill.innerHTML =
      (active ? ICON.sun(13) : ICON.moon(13)) +
      `<span>${active ? 'Màn hình luôn sáng' : 'Không giữ được'}</span>`;
  }

  /** Buộc dựng lại phần giữa vòng và cụm nút ở lần vẽ kế tiếp. */
  function invalidate() {
    byId('ringTxt').dataset.mode = '';
    lastControlsKey = '';
    lastPopKey = '';
    // Màn hình cài đặt cũng ghi đè #glow, nên quên màu cũ đi để lần vẽ tới đặt lại.
    lastThemeColor = '';
  }

  return { mount, render, renderWakeBadge, invalidate };
}
