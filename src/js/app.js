// @ts-check
/**
 * Điểm vào — nối kho cài đặt, engine, âm thanh, giữ màn hình sáng và hai view.
 *
 * Luồng dữ liệu một chiều:
 *   người dùng bấm → hành động → engine/store đổi state → sự kiện → view vẽ lại
 * View không tự giữ state buổi tập, và engine không biết DOM là gì.
 */

import { byId, show } from './dom.js';
import { ICON } from './icons.js';
import { createPrefs, memoryStorage } from './prefs.js';
import { createStore } from './store.js';
import { createEngine, STATUS } from './engine.js';
import { createAudio } from './audio.js';
import { createWakeSaver } from './wake.js';
import { THEME } from './theme.js';
import { createSettingsView } from './views/settings-view.js';
import { createTimerView } from './views/timer-view.js';

/** Nhịp vẽ. Không phải nhịp đếm — giờ luôn tính lại từ Date.now(). */
const TICK_MS = 100;

/**
 * localStorage có thể ném lỗi ngay khi chạm vào (Safari chế độ riêng tư, hết
 * quota, iframe bị chặn cookie). Thà mất cài đặt chứ không được vỡ app.
 */
function safeStorage() {
  try {
    const probe = '__bamgio_probe__';
    window.localStorage.setItem(probe, '1');
    window.localStorage.removeItem(probe);
    return window.localStorage;
  } catch {
    return memoryStorage();
  }
}

export function boot() {
  const store = createStore(createPrefs(safeStorage()));
  const engine = createEngine();
  const audio = createAudio({
    isMuted: () => store.get().muted,
    mixWithOthers: () => store.get().mixAudio,
  });
  const wake = createWakeSaver({
    video: byId('keepVid'),
    onChange: () => paintWakeBadge(),
  });

  /** @type {any} */
  let loop = null;
  /** 'settings' | 'timer' */
  let screen = 'settings';

  /* --------------------------- vòng lặp vẽ ---------------------------- */

  function startLoop() {
    if (loop !== null) return;
    loop = setInterval(() => engine.sync(), TICK_MS);
  }

  function stopLoop() {
    if (loop === null) return;
    clearInterval(loop);
    loop = null;
  }

  /* ------------------------- giữ màn hình sáng ------------------------ */

  /** Bật/tắt theo đúng ý người dùng và trạng thái hiện tại. */
  function syncWake() {
    const running = screen === 'timer' && engine.snapshot().status === STATUS.RUNNING;
    if (running && store.get().keepAwake) wake.enable();
    else wake.disable();
    paintWakeBadge();
  }

  function paintWakeBadge() {
    const running = screen === 'timer' && engine.snapshot().status === STATUS.RUNNING;
    timerView.renderWakeBadge({
      visible: running && store.get().keepAwake,
      active: wake.status().active,
    });
  }

  /* ---------------------------- hành động ----------------------------- */

  /** Bấm "Bắt đầu" ở màn hình cài đặt. */
  function startSession() {
    engine.load(store.get().settings);
    goToTimer();
    // Cả hai lời gọi này PHẢI nằm trong cú chạm, trước mọi await.
    audio.unlock();
    engine.start();
    syncWake();
  }

  /** Nút ▶ trên màn hình đếm giờ (từ ready hoặc paused). */
  function play() {
    audio.unlock();
    engine.start();
    syncWake();
  }

  function pause() {
    engine.pause();
    syncWake();
  }

  function reset() {
    engine.reset();
    timerView.invalidate();
    syncWake();
    timerView.render();
  }

  function skip() {
    engine.skip();
    timerView.render();
  }

  function restart() {
    audio.unlock();
    timerView.invalidate();
    engine.restart();
    syncWake();
    timerView.render();
  }

  function goToTimer() {
    screen = 'timer';
    timerView.invalidate();
    show(byId('settings'), false);
    show(byId('footer'), false);
    show(byId('timer'), true);
    timerView.render();
  }

  function goToSettings() {
    stopLoop();
    engine.reset();
    screen = 'settings';
    wake.disable();
    timerView.invalidate();
    show(byId('timer'), false);
    show(byId('settings'), true);
    show(byId('footer'), true);
    byId('glow').style.background =
      `radial-gradient(560px 380px at 50% 8%, ${THEME.work.dim}, transparent 70%)`;
    settingsView.render();
  }

  function toggleMute() {
    const next = !store.get().muted;
    store.setMuted(next);
    if (!next) audio.unlock();
  }

  function paintMute() {
    const muted = store.get().muted;
    const html = muted ? ICON.volumeOff(19) : ICON.volume(19);
    for (const id of ['muteS', 'muteT']) {
      const btn = byId(id);
      btn.innerHTML = html;
      btn.style.color = muted ? 'var(--dim)' : 'var(--fg2)';
      btn.setAttribute('aria-label', muted ? 'Bật tiếng' : 'Tắt tiếng');
    }
  }

  /* ------------------------------ views ------------------------------- */

  const settingsView = createSettingsView({ store, onStart: startSession });
  const timerView = createTimerView({
    engine,
    actions: {
      onPlay: play,
      onPause: pause,
      onReset: reset,
      onSkip: skip,
      onRestart: restart,
      onBack: goToSettings,
    },
  });

  /* ------------------------- nối engine với UI ------------------------ */

  engine.on('phase', ({ phase }) => audio.phaseChange(phase.type));
  engine.on('countdown', () => audio.countdown());
  engine.on('done', () => {
    stopLoop();
    wake.disable();
    audio.finished();
    paintWakeBadge();
  });
  engine.on('change', (snap) => {
    if (snap.status === STATUS.RUNNING) startLoop();
    else stopLoop();
    if (screen === 'timer') timerView.render();
  });

  store.subscribe(() => {
    paintMute();
    // Lật công tắc "Nghe nhạc app khác" phải ăn ngay, kể cả giữa buổi tập.
    audio.applySession();
    settingsView.render();
    syncWake();
  });

  /* ------------------------- sự kiện trình duyệt ---------------------- */

  // Quay lại app: hệ thống đã thu hồi wake lock và setInterval bị throttle khi
  // ở nền, nên phải xin lại lớp giữ sáng VÀ đồng bộ lại giờ theo đồng hồ thực.
  document.addEventListener('visibilitychange', () => {
    if (document.visibilityState !== 'visible') return;
    if (engine.snapshot().status === STATUS.RUNNING) {
      wake.reacquire();
      engine.sync();
    }
  });
  window.addEventListener('pageshow', () => {
    if (engine.snapshot().status === STATUS.RUNNING) {
      wake.reacquire();
      engine.sync();
    }
  });

  // Cú chạm đầu tiên ở bất cứ đâu cũng dùng để mở khoá audio của iOS.
  const unlockOnce = () => {
    audio.unlock();
    document.removeEventListener('pointerdown', unlockOnce);
  };
  document.addEventListener('pointerdown', unlockOnce);

  /* ------------------------------ khởi động --------------------------- */

  settingsView.mount();
  timerView.mount();
  byId('muteS').onclick = toggleMute;
  byId('muteT').onclick = toggleMute;
  paintMute();
  // Đặt loại audio session TRƯỚC khi có tiếng nào phát ra: mở app trong lúc
  // đang nghe nhạc thì không được cắt nhạc của người ta.
  audio.applySession();
  wake.prepare(); // nạp sẵn video để lúc bấm Bắt đầu là phát được ngay
  engine.load(store.get().settings);
  byId('glow').style.background =
    `radial-gradient(560px 380px at 50% 8%, ${THEME.work.dim}, transparent 70%)`;

  registerServiceWorker();
}

/** Service worker cần secure context, nên chỉ đăng ký ở https hoặc localhost. */
function registerServiceWorker() {
  const secure =
    location.protocol === 'https:' ||
    ['localhost', '127.0.0.1'].includes(location.hostname);
  if (!('serviceWorker' in navigator) || !secure) return;
  window.addEventListener('load', () => {
    navigator.serviceWorker.register('sw.js').catch(() => {});
  });
}

boot();
