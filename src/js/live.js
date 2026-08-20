// @ts-check
/**
 * Đưa buổi tập ra NGOÀI cửa sổ app: màn hình khoá, Control Center, và nút bấm
 * trên tai nghe.
 *
 * ĐỌC KỸ TRƯỚC KHI SỬA — vì sao không phải Live Activity thật.
 *
 * Live Activity của iOS là ActivityKit, và ActivityKit chỉ mở cho app native.
 * Bản iOS 27 có mở rộng thêm (Dynamic Island hiện cả khi xoay ngang, khung
 * StandBy phóng to 200%, khung `.small` cho Apple Watch và CarPlay Dashboard)
 * nhưng vẫn không có mẩu API nào cho web — Safari 27 không hề nhắc tới. Một
 * PWA thêm vào màn hình chính KHÔNG tạo được Live Activity, chấm hết. Đừng
 * mất thì giờ đi tìm cờ ẩn.
 *
 * Thứ web LÀM ĐƯỢC là Media Session: khai báo "trang này đang phát cái gì",
 * hệ điều hành dựng thẻ Now Playing ở màn hình khoá / Control Center, kèm
 * thanh tiến độ tự chạy và mấy nút điều khiển. Về mặt người dùng thì đúng
 * cái cần: liếc màn hình khoá là biết đang tập hay đang nghỉ, còn bao lâu.
 *
 * BA ĐIỀU PHẢI BIẾT, đừng hứa quá lời với người dùng:
 *
 *  1. Thẻ Now Playing chỉ hiện khi trang ĐANG GIỮ audio session của hệ thống.
 *     Trên iOS điều đó gắn với công tắc "Nghe nhạc app khác" (xem audio.js):
 *     bật trộn tiếng ⇒ session là AmbientSound ⇒ iOS cố tình KHÔNG dựng thẻ
 *     Now Playing cho loại này. Nên hai tính năng loại trừ nhau, và màn hình
 *     cài đặt phải nói thẳng ra chứ không được im lặng.
 *  2. Kể cả khi thẻ không hiện, việc đăng ký action handler vẫn có giá trị:
 *     nút play/pause trên tai nghe (bóp cuống AirPods) sẽ tạm dừng bộ đếm.
 *     Giữa buổi tập, không phải rút điện thoại ra là một cái lợi thật.
 *  3. Trên macOS Safari và Android thì Media Session chạy chắc chắn hơn iOS
 *     nhiều. App này dùng cả trên Mac nên phần đó không hề phí.
 *
 * Toàn bộ phụ thuộc đều tiêm vào (`win`, `nav`, `makeArtwork`) nên
 * tests/live.test.mjs kiểm được mà không cần trình duyệt.
 */

/** Tên app hiện ở dòng album của thẻ Now Playing. */
export const APP_NAME = 'Bấm giờ tập luyện';

/** Cạnh ảnh bìa sinh ra cho thẻ Now Playing (px). */
export const ARTWORK_SIZE = 512;

/**
 * Khoảng cách tối thiểu giữa hai lần đẩy vị trí xuống hệ điều hành. Vòng vẽ
 * chạy 10 lần/giây nhưng thanh tiến độ ngoài màn hình khoá chỉ đổi mỗi giây,
 * gọi dày hơn là đốt pin không đổi lấy gì.
 */
export const POSITION_THROTTLE_MS = 900;

/** Những hành động ta nhận từ màn hình khoá / tai nghe. */
export const ACTIONS = Object.freeze(['play', 'pause', 'stop', 'nexttrack']);

/**
 * @typedef {import('./activity.js').Activity} Activity
 */

/**
 * @param {object} deps
 * @param {any} [deps.win]  cửa sổ (cần MediaMetadata)
 * @param {any} [deps.nav]  navigator (cần mediaSession)
 * @param {(a: Activity) => (string|null)} [deps.makeArtwork]
 * @param {() => number} [deps.now]
 */
export function createLiveSurface(deps = {}) {
  const win = deps.win || (typeof window !== 'undefined' ? window : null);
  const nav = deps.nav || (win && win.navigator) || null;
  const now = deps.now || (() => Date.now());
  const makeArtwork = deps.makeArtwork || ((a) => defaultArtwork(win, a));

  /** Người dùng có bật công tắc hay không. */
  let want = false;
  /** Đã gắn action handler chưa — chỉ gắn một lần. */
  let bound = false;
  /** @type {Record<string, Function>} */
  let actions = {};
  /** Chữ ký của phần metadata đang đặt, để không dựng lại 10 lần/giây. */
  let metaKey = '';
  /** Loại pha của ảnh bìa đang dùng — vẽ lại canvas chỉ khi đổi pha. */
  let artKind = '';
  /** @type {string|null} */
  let artUrl = null;
  let lastPositionAt = -Infinity;

  /** Media Session có tồn tại trên trình duyệt này không. */
  function supported() {
    return !!(nav && nav.mediaSession);
  }

  function session() {
    return supported() ? nav.mediaSession : null;
  }

  /* ------------------------------ hành động ---------------------------- */

  /**
   * Nhận bảng hành động. Gọi một lần lúc khởi động; bật/tắt về sau đi qua
   * enable()/disable() chứ không gắn lại handler.
   * @param {Record<string, Function>} handlers
   */
  function bind(handlers) {
    actions = handlers || {};
  }

  function attachHandlers() {
    const ms = session();
    if (!ms || bound) return;
    bound = true;
    for (const name of ACTIONS) {
      // Trình duyệt có quyền từ chối từng hành động một bằng NotSupportedError,
      // nên bọc riêng từng cái — hỏng một cái không được kéo đổ mấy cái kia.
      try {
        ms.setActionHandler(name, () => {
          const fn = actions[name];
          if (fn) fn();
        });
      } catch {
        /* hành động này trình duyệt không nhận, bỏ qua */
      }
    }
  }

  function detachHandlers() {
    const ms = session();
    if (!ms || !bound) return;
    bound = false;
    for (const name of ACTIONS) {
      try {
        ms.setActionHandler(name, null);
      } catch {
        /* kệ */
      }
    }
  }

  /* ------------------------------ nội dung ----------------------------- */

  /**
   * Ba dòng chữ của thẻ Now Playing.
   *
   * CỐ Ý không nhét đồng hồ đếm ngược vào đây. Thanh tiến độ do
   * setPositionState() dựng đã tự chạy rồi, còn dựng lại MediaMetadata mỗi
   * giây thì iOS cho chữ nhấp nháy và chạy chữ như đổi bài hát. Chữ chỉ đổi
   * khi ĐỔI PHA, phần nhúc nhích để cho cái thanh lo.
   *
   * @param {Activity} a
   * @returns {{title:string, artist:string, album:string}}
   */
  function describe(a) {
    if (a.done) {
      return { title: 'Hoàn thành!', artist: a.subtitle, album: APP_NAME };
    }
    const head = a.paused ? `${a.title} (tạm dừng)` : a.title;
    return {
      title: a.repset ? `${head} · ${a.repset}` : head,
      artist: a.next ? `Tiếp theo: ${a.next}` : '',
      album: APP_NAME,
    };
  }

  /**
   * Đẩy trạng thái hiện tại ra hệ điều hành.
   * @param {Activity} a
   * @param {{elapsedMs:number, totalMs:number}} clock  mốc thời gian của CẢ buổi
   */
  function update(a, clock) {
    const ms = session();
    if (!ms || !want) return;
    if (!a || !a.live) {
      clear();
      return;
    }
    attachHandlers();

    const text = describe(a);
    const key = `${text.title}|${text.artist}|${a.kind}|${a.done ? 'd' : '-'}`;
    if (key !== metaKey) {
      metaKey = key;
      setMetadata(ms, a, text);
    }

    try {
      ms.playbackState = a.paused || a.done ? 'paused' : 'playing';
    } catch {
      /* thuộc tính chỉ đọc trên vài trình duyệt cũ */
    }

    pushPosition(ms, clock);
  }

  function setMetadata(ms, a, text) {
    if (!win || typeof win.MediaMetadata !== 'function') return;
    if (a.kind !== artKind) {
      artKind = a.kind;
      artUrl = safeArtwork(a);
    }
    try {
      ms.metadata = new win.MediaMetadata({
        title: text.title,
        artist: text.artist,
        album: text.album,
        artwork: artUrl
          ? [{ src: artUrl, sizes: `${ARTWORK_SIZE}x${ARTWORK_SIZE}`, type: 'image/png' }]
          : [],
      });
    } catch {
      /* dựng metadata hỏng thì thà không có thẻ còn hơn vỡ buổi tập */
    }
  }

  /**
   * Thanh tiến độ ngoài màn hình khoá — chạy theo CẢ buổi tập chứ không theo
   * từng pha, vì đó mới là thứ đáng liếc một cái là biết còn bao lâu nữa xong.
   *
   * setPositionState() rất khó tính: duration phải > 0, position không được
   * vượt duration, và playbackRate không được bằng 0 (kể cả lúc tạm dừng —
   * lúc đó ta ghim position lại và để rate là 1). Sai một cái là nó ném
   * TypeError, nên kẹp biên trước rồi mới gọi.
   */
  function pushPosition(ms, clock) {
    if (typeof ms.setPositionState !== 'function') return;
    if (!clock) return;
    const t = now();
    if (t - lastPositionAt < POSITION_THROTTLE_MS) return;
    lastPositionAt = t;

    const duration = Math.max(0, Number(clock.totalMs) || 0) / 1000;
    if (!(duration > 0)) return;
    const position = Math.min(duration, Math.max(0, Number(clock.elapsedMs) || 0) / 1000);
    try {
      ms.setPositionState({ duration, position, playbackRate: 1 });
    } catch {
      /* trình duyệt từ chối con số này — không đáng để làm vỡ gì cả */
    }
  }

  /* ------------------------------ bật / tắt ---------------------------- */

  /** Người dùng bật công tắc. Lần update() kế tiếp sẽ dựng thẻ. */
  function enable() {
    want = true;
  }

  /** Người dùng tắt công tắc — gỡ sạch, trả màn hình khoá lại cho app khác. */
  function disable() {
    want = false;
    clear();
    detachHandlers();
  }

  /** Xoá thẻ Now Playing nhưng giữ nguyên ý muốn của người dùng. */
  function clear() {
    const ms = session();
    metaKey = '';
    artKind = '';
    artUrl = null;
    lastPositionAt = -Infinity;
    if (!ms) return;
    try {
      ms.metadata = null;
    } catch {
      /* kệ */
    }
    try {
      ms.playbackState = 'none';
    } catch {
      /* kệ */
    }
  }

  /**
   * @param {Activity} a
   * @returns {string|null}
   */
  function safeArtwork(a) {
    try {
      return makeArtwork(a) || null;
    } catch {
      return null;
    }
  }

  function status() {
    return { supported: supported(), enabled: want, bound };
  }

  return { bind, update, enable, disable, clear, status, describe };
}

/* ------------------------------- ảnh bìa ------------------------------- */

/**
 * Vẽ ảnh bìa cho thẻ Now Playing: nền tối, một khối màu theo pha, tên pha và
 * dòng rep/hiệp. Cố tình KHÔNG vẽ đồng hồ đếm ngược — ảnh chỉ được vẽ lại khi
 * đổi pha (xem setMetadata), vẽ số vào là số đứng yên và sai ngay giây sau.
 *
 * Tách riêng và nhận `ctx` từ ngoài để test được bằng canvas giả.
 *
 * @param {any} ctx  CanvasRenderingContext2D (hoặc đồ giả trong test)
 * @param {import('./activity.js').Activity} a
 * @param {number} size
 */
export function drawArtwork(ctx, a, size) {
  const pad = Math.round(size * 0.12);

  ctx.fillStyle = '#0A0C10';
  ctx.fillRect(0, 0, size, size);

  // Vệt màu của pha chạy dọc mép trái — nhìn thumbnail bé tí vẫn phân biệt
  // được đang tập hay đang nghỉ.
  ctx.fillStyle = a.color;
  ctx.fillRect(0, 0, Math.round(size * 0.06), size);

  ctx.fillStyle = a.color;
  ctx.textBaseline = 'alphabetic';
  ctx.font = `700 ${Math.round(size * 0.13)}px -apple-system, system-ui, sans-serif`;
  ctx.fillText(a.title, pad, Math.round(size * 0.46));

  ctx.fillStyle = '#A1A1AA';
  ctx.font = `500 ${Math.round(size * 0.075)}px -apple-system, system-ui, sans-serif`;
  ctx.fillText(a.repset || a.subtitle || '', pad, Math.round(size * 0.6));

  ctx.fillStyle = '#71717A';
  ctx.font = `500 ${Math.round(size * 0.06)}px -apple-system, system-ui, sans-serif`;
  ctx.fillText(APP_NAME, pad, size - pad);
}

/**
 * Ảnh bìa mặc định — dựng canvas ngoài DOM rồi xuất PNG dạng data URI. Không
 * có canvas (test chạy trên Node) thì trả null và thẻ vẫn hiện, chỉ thiếu ảnh.
 *
 * @param {any} win
 * @param {import('./activity.js').Activity} a
 * @returns {string|null}
 */
export function defaultArtwork(win, a) {
  if (!win || !win.document || typeof win.document.createElement !== 'function') return null;
  try {
    const canvas = win.document.createElement('canvas');
    canvas.width = ARTWORK_SIZE;
    canvas.height = ARTWORK_SIZE;
    const ctx = canvas.getContext && canvas.getContext('2d');
    if (!ctx) return null;
    drawArtwork(ctx, a, ARTWORK_SIZE);
    return canvas.toDataURL('image/png');
  } catch {
    return null;
  }
}
