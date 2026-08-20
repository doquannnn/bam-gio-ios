/**
 * Đồ nghề dùng chung cho test. File này KHÔNG phải test — tên không khớp mẫu
 * `*.test.mjs` nên `node --test` bỏ qua.
 */

/**
 * Đồng hồ giả để tua thời gian. Tiêm vào engine qua `createEngine({ now })`.
 * @param {number} [start]
 */
export function fakeClock(start = 1_700_000_000_000) {
  let t = start;
  return {
    now: () => t,
    /** @param {number} ms */
    advance(ms) {
      t += ms;
      return t;
    },
  };
}

/**
 * Ghi lại mọi sự kiện engine bắn ra, để test khẳng định "bíp đúng mấy lần".
 * @param {{on: (name: string, fn: Function) => void}} engine
 */
export function recordEvents(engine) {
  const log = { phase: [], countdown: [], done: 0, change: 0 };
  engine.on('phase', (e) => log.phase.push(e.index));
  engine.on('countdown', (e) => log.countdown.push(e.secondsLeft));
  engine.on('done', () => (log.done += 1));
  engine.on('change', () => (log.change += 1));
  return log;
}

/**
 * Chạy vòng lặp vẽ giả: tua `totalMs` bằng những bước `stepMs` và sync mỗi bước,
 * đúng như setInterval(TICK_MS) làm trên máy thật.
 */
export function runFor(engine, clock, totalMs, stepMs = 100) {
  for (let elapsed = 0; elapsed < totalMs; elapsed += stepMs) {
    clock.advance(stepMs);
    engine.sync();
  }
}

/** Kho lưu giả, thay cho localStorage. */
export function fakeStorage(initial = {}) {
  const map = new Map(Object.entries(initial));
  return {
    getItem: (k) => (map.has(k) ? map.get(k) : null),
    setItem: (k, v) => void map.set(k, String(v)),
    dump: () => Object.fromEntries(map),
  };
}

/** Kho lưu luôn ném lỗi — giả lập Safari riêng tư / hết quota. */
export function throwingStorage() {
  return {
    getItem() {
      throw new Error('storage bị chặn');
    },
    setItem() {
      throw new Error('storage bị chặn');
    },
  };
}

/**
 * Thẻ <video> giả, đủ để wake.js làm việc.
 * `play()` trả promise nên test kiểm được cả nhánh thành công lẫn bị chặn.
 */
export function fakeVideo({ canPlayMp4 = true, playRejects = false, duration = 1 } = {}) {
  /** @type {Map<string, Function[]>} */
  const handlers = new Map();

  const v = {
    src: '',
    muted: false,
    loop: false,
    playsInline: false,
    paused: true,
    currentTime: 0,
    duration,
    playCalls: 0,
    loadCalls: 0,
    canPlayType: (type) => (canPlayMp4 && type.includes('mp4') ? 'probably' : ''),
    getAttribute: (name) => (name === 'src' ? v.src || null : null),
    addEventListener(name, fn) {
      handlers.set(name, [...(handlers.get(name) || []), fn]);
    },
    /** Bắn sự kiện như trình duyệt thật. */
    emit(name) {
      for (const fn of handlers.get(name) || []) fn();
    },
    listenerCount: (name) => (handlers.get(name) || []).length,
    load() {
      v.loadCalls += 1;
    },
    play() {
      v.playCalls += 1;
      if (playRejects) return Promise.reject(new Error('bị chặn'));
      v.paused = false;
      return Promise.resolve();
    },
    pause() {
      v.paused = true;
      v.emit('pause');
    },
    /** Dừng ngầm, KHÔNG bắn sự kiện — mô phỏng lúc trình duyệt nuốt mất event. */
    stall() {
      v.paused = true;
    },
    /** Tua tới `t` giây rồi bắn timeupdate, như khi video đang phát. */
    tick(t) {
      v.currentTime = t;
      v.emit('timeupdate');
    },
  };
  return v;
}

/** navigator giả có wakeLock. `grant:false` ⇒ luôn từ chối như khi pin yếu. */
export function fakeNavigator({ grant = true } = {}) {
  const sentinels = [];
  return {
    sentinels,
    wakeLock: {
      request: async () => {
        if (!grant) throw new Error('bị từ chối');
        const listeners = [];
        const s = {
          released: false,
          addEventListener: (_n, fn) => listeners.push(fn),
          release: async () => {
            s.released = true;
            listeners.forEach((fn) => fn());
          },
          /** Giả lập hệ điều hành tự thu hồi khi app xuống nền. */
          revoke: () => {
            s.released = true;
            listeners.forEach((fn) => fn());
          },
        };
        sentinels.push(s);
        return s;
      },
    },
  };
}

/** Chờ cho hàng đợi microtask chạy hết (các promise trong wake.js). */
export const flush = () => new Promise((r) => setTimeout(r, 0));

/**
 * navigator + window giả có Media Session, đủ để live.js làm việc.
 * Ghi lại mọi lần gán để test đếm được "dựng lại metadata mấy lần".
 *
 * @param {{support?: boolean, hasMetadataCtor?: boolean, hasPositionState?: boolean,
 *          throwOn?: string[]}} [opts]
 */
export function fakeMedia(opts = {}) {
  const {
    support = true,
    hasMetadataCtor = true,
    hasPositionState = true,
    throwOn = [],
  } = opts;

  const log = {
    metadata: [],
    playbackState: [],
    position: [],
    handlers: new Map(),
    setHandlerCalls: [],
  };

  const mediaSession = {
    _metadata: null,
    _playbackState: 'none',
    get metadata() {
      return this._metadata;
    },
    set metadata(v) {
      this._metadata = v;
      log.metadata.push(v);
    },
    get playbackState() {
      return this._playbackState;
    },
    set playbackState(v) {
      this._playbackState = v;
      log.playbackState.push(v);
    },
    setActionHandler(name, fn) {
      log.setHandlerCalls.push(name);
      if (throwOn.includes(name)) throw new Error('không nhận hành động này');
      if (fn) log.handlers.set(name, fn);
      else log.handlers.delete(name);
    },
  };
  if (hasPositionState) {
    mediaSession.setPositionState = (state) => {
      if (!(state.duration > 0)) throw new TypeError('duration phải > 0');
      if (state.position > state.duration) throw new TypeError('position vượt duration');
      if (!state.playbackRate) throw new TypeError('playbackRate không được 0');
      log.position.push(state);
    };
  }

  const nav = support ? { mediaSession } : {};

  /** Đồ giả của MediaMetadata — chỉ giữ lại những gì được truyền vào. */
  class FakeMetadata {
    constructor(init) {
      Object.assign(this, init);
    }
  }

  const win = { navigator: nav };
  if (hasMetadataCtor) win.MediaMetadata = FakeMetadata;

  return { win, nav, ms: mediaSession, log, fire: (name) => log.handlers.get(name)?.() };
}

/**
 * Canvas 2D giả — ghi lại từng lệnh vẽ theo thứ tự, để test kiểm được ảnh bìa
 * mà không cần trình duyệt.
 */
export function fakeCtx() {
  const ops = [];
  return {
    ops,
    fillStyle: '',
    font: '',
    textBaseline: '',
    fillRect(...a) {
      ops.push({ op: 'fillRect', fill: this.fillStyle, args: a });
    },
    fillText(text, x, y) {
      ops.push({ op: 'fillText', fill: this.fillStyle, font: this.font, text, x, y });
    },
  };
}
