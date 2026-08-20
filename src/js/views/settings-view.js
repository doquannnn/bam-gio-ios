// @ts-check
/** Màn hình cài đặt: các ô số, công tắc giữ màn hình sáng, tổng kết buổi tập. */

import { byId } from '../dom.js';
import { ICON } from '../icons.js';
import { fmt, parseCount } from '../format.js';
import { LIMITS, buildSchedule, describeStructure, totalSets } from '../schedule.js';
import { createHoldRepeater } from '../hold.js';
import { paintTimeline } from './timeline.js';

/** Định nghĩa các ô nhập. `step` là bước nhảy của nút +/−. */
export const FIELDS = [
  { group: 'grpCount', key: 'reps', label: 'Số rep', hint: 'Mỗi rep gồm nhiều hiệp', step: 1 },
  { group: 'grpCount', key: 'sets', label: 'Số hiệp mỗi rep', hint: 'Số lần tập trong một rep', step: 1 },
  { group: 'grpTime', key: 'work', label: 'Thời gian mỗi hiệp', hint: 'Giây tập trong 1 hiệp', step: 5 },
  { group: 'grpTime', key: 'restSet', label: 'Nghỉ giữa các hiệp', hint: 'Trong cùng một rep', step: 5 },
  { group: 'grpTime', key: 'restRep', label: 'Nghỉ giữa các rep', hint: 'Sau khi xong hết hiệp của một rep', step: 5 },
  { group: 'grpTime', key: 'prep', label: 'Chuẩn bị trước khi bắt đầu', hint: 'Đếm ngược trước hiệp đầu tiên', step: 5 },
];

/**
 * @param {object} deps
 * @param {ReturnType<import('../store.js').createStore>} deps.store
 * @param {() => void} deps.onStart
 */
export function createSettingsView(deps) {
  const { store, onStart } = deps;
  /** @type {Record<string, HTMLInputElement>} */
  const inputs = {};

  function buildFields() {
    for (const f of FIELDS) {
      const wrap = document.createElement('div');
      wrap.className = 'card field';
      wrap.innerHTML = `
        <div class="field-l"><b>${f.label}</b><span>${f.hint}</span></div>
        <div class="field-c">
          <button class="icon-btn b44" data-step="-1" aria-label="Giảm ${f.label}">${ICON.minus(18)}</button>
          <input class="num" type="text" inputmode="numeric" pattern="[0-9]*" enterkeyhint="done" aria-label="${f.label}">
          <button class="icon-btn b44" data-step="1" aria-label="Tăng ${f.label}">${ICON.plus(18)}</button>
        </div>`;
      byId(f.group).appendChild(wrap);

      const input = /** @type {HTMLInputElement} */ (wrap.querySelector('input'));
      inputs[f.key] = input;
      wireInput(input, f);
      wireHoldButtons(wrap, f);
    }
  }

  /** Gõ số trực tiếp. Chỉ chốt giá trị lúc blur để không chặn người đang gõ. */
  function wireInput(input, f) {
    input.addEventListener('focus', () =>
      requestAnimationFrame(() => input.select && input.select())
    );
    input.addEventListener('input', () => {
      input.value = input.value.replace(/[^0-9]/g, '').slice(0, 4);
    });
    input.addEventListener('blur', () => {
      const n = parseCount(input.value);
      store.setSetting(f.key, n === null ? LIMITS[f.key].min : n);
      // Kho có thể đã kẹp giá trị; luôn vẽ lại theo kho, không theo ô nhập.
      input.value = String(store.get().settings[f.key]);
    });
    input.addEventListener('keydown', (e) => {
      if (e.key === 'Enter') input.blur();
    });
  }

  /**
   * Gắn sự kiện chạm vào bộ lặp trong hold.js. Phần "chỉ một ngón một lúc" nằm
   * trong hold.js; ở đây chỉ lo chuyện DOM.
   *
   * Nhả tay nghe ở WINDOW chứ không riêng ở nút: thả ngón ngoài rìa nút, hay
   * trình duyệt nuốt mất sự kiện trên nút, thì vẫn phải dừng.
   */
  function wireHoldButtons(wrap, f) {
    wrap.querySelectorAll('[data-step]').forEach((btn) => {
      const dir = Number(/** @type {HTMLElement} */ (btn).dataset.step);
      const hold = createHoldRepeater({
        step: () => store.bumpSetting(f.key, dir * f.step),
      });

      const onRelease = (e) => {
        hold.release(e.pointerId);
        if (hold.isHeld()) return;
        window.removeEventListener('pointerup', onRelease);
        window.removeEventListener('pointercancel', onRelease);
      };

      btn.addEventListener('pointerdown', (e) => {
        e.preventDefault();
        if (document.activeElement instanceof HTMLElement) document.activeElement.blur();
        if (!hold.press(e.pointerId)) return;
        window.addEventListener('pointerup', onRelease);
        window.addEventListener('pointercancel', onRelease);
      });

      btn.addEventListener('pointerleave', onRelease);
      btn.addEventListener('contextmenu', (e) => e.preventDefault());
    });
  }

  /**
   * Một công tắc: bấm hoặc Enter/Space đều lật.
   * @param {string} id
   * @param {() => void} toggle
   */
  function wireSwitch(id, toggle) {
    const sw = byId(id);
    sw.onclick = toggle;
    sw.onkeydown = (e) => {
      if (e.key === 'Enter' || e.key === ' ') {
        e.preventDefault();
        toggle();
      }
    };
  }

  function wireSwitches() {
    wireSwitch('wakeSw', () => store.setKeepAwake(!store.get().keepAwake));
    wireSwitch('mixSw', () => store.setMixAudio(!store.get().mixAudio));
    wireSwitch('liveSw', () => store.setLiveActivity(!store.get().liveActivity));
  }

  /** Vẽ lại toàn bộ màn hình cài đặt theo kho. */
  function render() {
    const { settings, keepAwake, mixAudio, liveActivity } = store.get();

    for (const key of Object.keys(inputs)) {
      const want = String(settings[key]);
      // Không đè lên ô người dùng đang gõ dở.
      if (document.activeElement !== inputs[key] && inputs[key].value !== want) {
        inputs[key].value = want;
      }
    }

    const schedule = buildSchedule(settings);
    byId('totSets').textContent = `${totalSets(settings)} hiệp`;
    byId('totTime').textContent = fmt(schedule.totalMs / 1000);
    byId('structNote').textContent = describeStructure(settings);
    paintTimeline(byId('tlPreview'), schedule.phases);

    byId('wakeSw').setAttribute('aria-checked', keepAwake ? 'true' : 'false');
    byId('wakeHint').textContent = keepAwake
      ? 'Chặn iPhone/Mac tự tắt màn hình khi đang chạy'
      : 'Đang tắt — thiết bị sẽ ngủ theo cài đặt hệ thống';

    // Nói thẳng cái đánh đổi ra: iOS không cho vừa trộn tiếng vừa bỏ qua công
    // tắc Silent (xem audio.js), nên mỗi chiều đều phải kèm cái mất đi.
    byId('mixSw').setAttribute('aria-checked', mixAudio ? 'true' : 'false');
    byId('mixHint').textContent = mixAudio
      ? 'Nhạc YouTube, Apple Music chạy tiếp — bíp theo công tắc Silent'
      : 'Đang tắt — bíp kêu cả khi gạt Silent, nhưng nhạc app khác bị dừng';

    // Cũng nói thẳng nốt cái ràng buộc của thẻ màn hình khoá: iOS chỉ dựng thẻ
    // Now Playing cho trang đang GIỮ audio session, mà giữ session thì lại
    // đúng là lúc công tắc trộn tiếng ở trên đang tắt. Hai thứ loại trừ nhau
    // (xem live.js) — im lặng để người ta bật lên rồi thắc mắc "sao không
    // thấy gì" là tệ hơn nhiều.
    byId('liveSw').setAttribute('aria-checked', liveActivity ? 'true' : 'false');
    byId('liveHint').textContent = !liveActivity
      ? 'Đang tắt — màn hình khoá giữ nguyên điều khiển nhạc của app khác'
      : mixAudio
        ? 'Nút tai nghe tạm dừng được; muốn hiện hẳn ở màn hình khoá thì tắt "Nghe nhạc app khác"'
        : 'Hiện buổi tập ở màn hình khoá & Control Center, nút tai nghe tạm dừng được';
  }

  function mount() {
    byId('brandIco').innerHTML = `<span style="color:#052E1B;display:flex">${ICON.bell(20)}</span>`;
    byId('startBtn').innerHTML = ICON.play(22) + '<span>Bắt đầu</span>';
    byId('startBtn').onclick = onStart;
    buildFields();
    wireSwitches();
    render();
  }

  return { mount, render };
}
