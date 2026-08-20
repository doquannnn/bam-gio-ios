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
import { buildActivity, isLiveStatus } from './activity.js';
import { createLiveSurface } from './live.js';
import { createSettingsView } from './views/settings-view.js';
import { createTimerView } from './views/timer-view.js';
import { createActivityView } from './views/activity-view.js';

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
  // Thẻ ở màn hình khoá / Control Center. Không hỗ trợ thì mọi lời gọi thành
  // vô hại, nên không cần rào if ở chỗ dùng.
  const live = createLiveSurface({});

  /** @type {any} */
  let loop = null;
  /** 'settings' | 'timer' */
  let screen = 'settings';
  /** Màu nền mờ đang vẽ, để khỏi ghi lại #glow mỗi nhịp. */
  let lastGlow = '';
  /** 'live' | 'idle' — dạng hiện tại của nút lớn dưới màn hình cài đặt. */
  let lastCtaKey = '';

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

  /* --------------------------- buổi tập sống -------------------------- */

  /**
   * Có buổi tập nào đáng giữ lại không. Đây là bản lề của cả tính năng Live
   * Activity: chỉ khi câu trả lời là "không" thì rời màn hình đếm giờ mới được
   * phép xoá buổi tập đi.
   *
   * Hỏi activity.js chứ không tự so chuỗi ở đây — thẻ Live Activity cũng hỏi
   * đúng hàm ấy để quyết định hiện hay ẩn, và hai chỗ này không được phép lệch.
   */
  function isLive() {
    return isLiveStatus(engine.snapshot().status);
  }

  /** @param {string} dim màu mờ của pha */
  function paintGlow(dim) {
    if (dim === lastGlow) return;
    lastGlow = dim;
    byId('glow').style.background =
      `radial-gradient(560px 380px at 50% 8%, ${dim}, transparent 70%)`;
  }

  /* ------------------------- giữ màn hình sáng ------------------------ */

  /**
   * Bật/tắt theo đúng ý người dùng và trạng thái hiện tại.
   *
   * CỐ Ý không hỏi đang ở màn hình nào: buổi tập chạy tiếp khi ta quay về màn
   * hình cài đặt, mà nó vẫn đang đếm và vẫn sắp bíp, nên màn hình vẫn phải sáng.
   */
  function syncWake() {
    const running = engine.snapshot().status === STATUS.RUNNING;
    if (running && store.get().keepAwake) wake.enable();
    else wake.disable();
    paintWakeBadge();
  }

  function paintWakeBadge() {
    const running = engine.snapshot().status === STATUS.RUNNING;
    timerView.renderWakeBadge({
      visible: screen === 'timer' && running && store.get().keepAwake,
      active: wake.status().active,
    });
  }

  /* --------------------------- thẻ Live Activity ---------------------- */

  /** Đẩy trạng thái ra màn hình khoá. Không bật công tắc thì đây là no-op. */
  function pushLive() {
    const snap = engine.snapshot();
    live.update(buildActivity(snap), {
      elapsedMs: snap.elapsedMs,
      totalMs: snap.totalMs,
    });
  }

  /**
   * Nút lớn dưới màn hình cài đặt đổi vai khi có buổi tập đang chạy: không còn
   * là "Bắt đầu" (bấm vào là xoá mất buổi đang dở) mà là đường quay về nó.
   * Muốn bắt đầu buổi mới thì bấm "Kết thúc" trên thẻ trước.
   */
  function paintStartCta() {
    const key = isLive() ? 'live' : 'idle';
    if (key === lastCtaKey) return;
    lastCtaKey = key;
    const btn = byId('startBtn');
    if (key === 'live') {
      btn.innerHTML = ICON.openUp(21) + '<span>Quay lại buổi tập</span>';
      btn.onclick = goToTimer;
    } else {
      btn.innerHTML = ICON.play(22) + '<span>Bắt đầu</span>';
      btn.onclick = startSession;
    }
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
    activityView.invalidate();
    lastGlow = '';
    show(byId('settings'), false);
    show(byId('footer'), false);
    show(byId('timer'), true);
    activityView.render(); // ẩn thẻ đi — màn hình đếm giờ đã là bản đầy đủ rồi
    timerView.render();
    // Nhãn giữ-màn-hình-sáng sống trên màn hình đếm giờ nhưng wake.onChange thì
    // bắn cả lúc ta đang đứng ở màn hình cài đặt — và lúc đó paintWakeBadge ẩn
    // nó đi. Không vẽ lại ở đây thì quay về buổi tập đang chạy mà nhãn mất tiêu.
    paintWakeBadge();
  }

  /**
   * Về màn hình cài đặt.
   *
   * KHÔNG còn reset engine khi buổi tập đang dở. Trước đây bấm "Cài đặt" giữa
   * hiệp là mất trắng buổi tập — chỉ muốn liếc xem mình đặt bao nhiêu giây nghỉ
   * thôi cũng phải làm lại từ đầu. Giờ buổi tập chạy tiếp và hiện lên thành thẻ
   * Live Activity ở đầu màn hình; muốn dừng hẳn thì bấm "Kết thúc" trên thẻ.
   */
  function goToSettings() {
    screen = 'settings';
    if (!isLive()) {
      stopLoop();
      engine.reset();
      wake.disable();
    }
    timerView.invalidate();
    activityView.invalidate();
    lastGlow = '';
    show(byId('timer'), false);
    show(byId('settings'), true);
    show(byId('footer'), true);
    settingsView.render();
    paintSettingsScreen();
  }

  /** Phần màn hình cài đặt phụ thuộc buổi tập: thẻ, nền mờ, nút lớn. */
  function paintSettingsScreen() {
    const a = activityView.render();
    paintGlow(a.live ? a.dim : THEME.work.dim);
    paintStartCta();
  }

  /** Nút "Kết thúc" trên thẻ: dẹp buổi tập, trả màn hình cài đặt về bình thường. */
  function endSession() {
    engine.reset();
    syncWake();
    live.clear();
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
  const activityView = createActivityView({
    engine,
    // Thẻ chỉ có chỗ đứng ở màn hình cài đặt. Trên màn hình đếm giờ thì chính
    // cái vòng tròn đã là bản đầy đủ nhất rồi, thêm thẻ nữa là thừa.
    canShow: () => screen === 'settings',
    actions: {
      onPlay: play,
      onPause: pause,
      onSkip: skip,
      onOpen: goToTimer,
      onEnd: endSession,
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
    else paintSettingsScreen();
    pushLive();
  });

  store.subscribe(() => {
    paintMute();
    // Lật công tắc "Nghe nhạc app khác" phải ăn ngay, kể cả giữa buổi tập.
    audio.applySession();
    syncLive();
    settingsView.render();
    syncWake();
  });

  /** Công tắc "Điều khiển ở màn hình khoá" — bật thì dựng thẻ, tắt thì gỡ sạch. */
  function syncLive() {
    if (store.get().liveActivity) live.enable();
    else live.disable();
    pushLive();
  }

  // Nút bấm đến từ ngoài app: thẻ màn hình khoá, Control Center, hoặc cuống tai
  // nghe. Chúng chạy NGOÀI cử chỉ chạm nên audio/video có thể bị iOS chặn —
  // audio.js và wake.js đều đã nuốt lỗi sẵn, không cần rào thêm ở đây.
  live.bind({
    play,
    pause,
    stop: endSession,
    nexttrack: skip,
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
  activityView.mount();
  byId('muteS').onclick = toggleMute;
  byId('muteT').onclick = toggleMute;
  paintMute();
  // Đặt loại audio session TRƯỚC khi có tiếng nào phát ra: mở app trong lúc
  // đang nghe nhạc thì không được cắt nhạc của người ta.
  audio.applySession();
  syncLive();
  wake.prepare(); // nạp sẵn video để lúc bấm Bắt đầu là phát được ngay
  engine.load(store.get().settings);
  paintGlow(THEME.work.dim);
  paintStartCta();
  activityView.render();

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
