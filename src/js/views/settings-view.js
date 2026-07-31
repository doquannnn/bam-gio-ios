// @ts-check
/** Màn hình cài đặt: các ô số, công tắc giữ màn hình sáng, tổng kết buổi tập. */

import { byId } from '../dom.js';
import { ICON } from '../icons.js';
import { fmt, parseCount } from '../format.js';
import { LIMITS, buildSchedule, describeStructure, totalSets } from '../schedule.js';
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

/** Nhấn giữ nút +/−: chờ lần đầu, rồi tăng tốc dần tới mức nhanh nhất. */
const HOLD_FIRST_MS = 430;
const HOLD_FASTEST_MS = 55;
const HOLD_ACCEL = 0.88;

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

  function wireHoldButtons(wrap, f) {
    wrap.querySelectorAll('[data-step]').forEach((btn) => {
      const dir = Number(/** @type {HTMLElement} */ (btn).dataset.step);
      /** @type {any} */
      let timer = null;

      const stop = () => {
        if (timer) {
          clearTimeout(timer);
          timer = null;
        }
      };

      btn.addEventListener('pointerdown', (e) => {
        e.preventDefault();
        if (document.activeElement instanceof HTMLElement) document.activeElement.blur();
        store.bumpSetting(f.key, dir * f.step);
        const repeat = (delay) => {
          timer = setTimeout(() => {
            store.bumpSetting(f.key, dir * f.step);
            repeat(Math.max(HOLD_FASTEST_MS, delay * HOLD_ACCEL));
          }, delay);
        };
        repeat(HOLD_FIRST_MS);
      });

      ['pointerup', 'pointerleave', 'pointercancel'].forEach((ev) =>
        btn.addEventListener(ev, stop)
      );
      btn.addEventListener('contextmenu', (e) => e.preventDefault());
    });
  }

  function wireWakeSwitch() {
    const sw = byId('wakeSw');
    const toggle = () => store.setKeepAwake(!store.get().keepAwake);
    sw.onclick = toggle;
    sw.onkeydown = (e) => {
      if (e.key === 'Enter' || e.key === ' ') {
        e.preventDefault();
        toggle();
      }
    };
  }

  /** Vẽ lại toàn bộ màn hình cài đặt theo kho. */
  function render() {
    const { settings, keepAwake } = store.get();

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

    const sw = byId('wakeSw');
    sw.setAttribute('aria-checked', keepAwake ? 'true' : 'false');
    byId('wakeHint').textContent = keepAwake
      ? 'Chặn iPhone/Mac tự tắt màn hình khi đang chạy'
      : 'Đang tắt — thiết bị sẽ ngủ theo cài đặt hệ thống';
  }

  function mount() {
    byId('brandIco').innerHTML = `<span style="color:#052E1B;display:flex">${ICON.bell(20)}</span>`;
    byId('startBtn').innerHTML = ICON.play(22) + '<span>Bắt đầu</span>';
    byId('startBtn').onclick = onStart;
    buildFields();
    wireWakeSwitch();
    render();
  }

  return { mount, render };
}
