// @ts-check
/**
 * Giữ màn hình luôn sáng khi đang tập.
 *
 * HAI LỚP, CHẠY SONG SONG — đừng biến lớp B thành "chỉ dùng khi lớp A hỏng":
 *
 *   Lớp A — navigator.wakeLock.request('screen'). Chuẩn, nhẹ, nhưng trên PWA
 *           iOS có lúc xin được sentinel mà hệ thống vẫn cho màn hình ngủ
 *           (bug WebKit trong khoảng iOS 16.4–18.3). Xin thành công KHÔNG có
 *           nghĩa là màn hình sẽ sáng.
 *   Lớp B — thẻ <video> 1px muted loop. Trong lúc video còn phát, iOS coi như
 *           màn hình đang được dùng và không tính giờ auto-lock. Đây mới là lớp
 *           thực sự cứu được pha nghỉ dài.
 *
 * Chạy cả hai cùng lúc mới là thứ chặn được màn hình tắt giữa pha nghỉ 1 phút.
 *
 * WATCHDOG: hệ thống thu hồi wake lock mỗi khi app xuống nền, và iOS có thể tạm
 * dừng video khi bị ngắt (cuộc gọi, chuyển app, tai nghe rút ra). Cứ WATCHDOG_MS
 * một lần ta kiểm tra và xin/phát lại — rẻ hơn nhiều so với việc màn hình tắt
 * giữa hiệp.
 *
 * GỌI TỪ ĐÂU: enable() phải được gọi TRONG một cử chỉ chạm của người dùng, và
 * nó phát video ĐỒNG BỘ trước khi đụng tới bất kỳ await nào — hết cú chạm là
 * iOS chặn play().
 */

import { pickVideoSource } from './wake-video.js';

/**
 * Nhịp kiểm tra lại. Phải nhỏ hơn HẲN mức auto-lock ngắn nhất của iOS (30 giây),
 * và đủ dày để một pha nghỉ 1 phút không có khoảng trống nào cả hai lớp cùng chết.
 * Mỗi nhịp gần như không tốn gì: chỉ vài phép so sánh, chỉ xin lại khi đã hỏng.
 */
export const WATCHDOG_MS = 4000;

/** Khoảng cách tối thiểu giữa hai lần thử play() do sự kiện kích hoạt. */
export const REPLAY_THROTTLE_MS = 400;

/**
 * Thuộc tính `loop` KHÔNG đáng tin: đo trên trình duyệt thật thấy clip ngắn
 * phát hết một vòng rồi dừng hẳn (paused = true, currentTime = 0) chứ không
 * lặp. Lúc đó lớp B chết và màn hình lại ngủ giữa pha nghỉ.
 *
 * Nên: không bao giờ để video chạm tới cuối. Còn LOOP_SEEK_MARGIN giây nữa là
 * hết thì tua ngược về LOOP_SEEK_TO — video phát mãi và không bao giờ 'ended'.
 *
 * Đo theo phần CÒN LẠI chứ không phải mốc cố định: nguồn MP4 đã được kéo dài
 * thành 1 tiếng (xem scripts/make-wake-video.mjs) nên nó gần như không bao giờ
 * chạm ngưỡng này, khỏi tua vô ích. Còn nguồn WebM 1 giây thì vẫn được đỡ.
 */
export const LOOP_SEEK_MARGIN = 0.5;
export const LOOP_SEEK_TO = 0.05;

/**
 * @typedef {object} WakeStatus
 * @property {boolean} lock   lớp A đang giữ được
 * @property {boolean} video  lớp B đang phát
 * @property {boolean} active còn ít nhất một lớp sống
 */

/**
 * @param {object} deps
 * @param {HTMLVideoElement|null} deps.video  thẻ video 1px
 * @param {(s: WakeStatus) => void} [deps.onChange] gọi lại mỗi khi trạng thái đổi
 * @param {typeof navigator} [deps.nav]
 * @param {(fn: Function, ms: number) => any} [deps.setIntervalFn]
 * @param {(id: any) => void} [deps.clearIntervalFn]
 * @param {() => number} [deps.now]
 */
export function createWakeSaver(deps) {
  const video = deps.video;
  const nav = deps.nav || (typeof navigator !== 'undefined' ? navigator : null);
  const onChange = deps.onChange || (() => {});
  const setIntervalFn = deps.setIntervalFn || ((fn, ms) => setInterval(fn, ms));
  const clearIntervalFn = deps.clearIntervalFn || ((id) => clearInterval(id));
  const now = deps.now || (() => Date.now());

  /** @type {any} */
  let sentinel = null;
  /** @type {any} */
  let watchdog = null;
  /** Người dùng có muốn giữ sáng hay không — nguồn sự thật của mọi quyết định. */
  let want = false;
  let lockOk = false;
  let videoOk = false;
  let loopGuarded = false;
  let lastPlayAt = -Infinity;
  let lastKey = '';
  /**
   * Tăng mỗi lần disable(). Lời xin wake lock là bất đồng bộ, nên kết quả có
   * thể về SAU khi người dùng đã tắt; đối chiếu số đời để vứt bỏ kết quả muộn.
   */
  let generation = 0;

  function status() {
    return { lock: lockOk, video: videoOk, active: lockOk || videoOk };
  }

  /** Chỉ báo ra ngoài khi trạng thái thực sự đổi, tránh vẽ lại vô ích. */
  function notify() {
    const s = status();
    const key = `${s.lock}|${s.video}`;
    if (key === lastKey) return;
    lastKey = key;
    onChange(s);
  }

  /* ------------------------------- lớp A ------------------------------- */

  async function requestLock() {
    if (!nav || !('wakeLock' in nav)) return;
    if (sentinel && !sentinel.released) return;
    const gen = generation;
    try {
      // @ts-ignore — wakeLock chưa có trong lib dom của mọi phiên bản TS
      const fresh = await nav.wakeLock.request('screen');
      // Trong lúc chờ, người dùng có thể đã bấm Tạm dừng / buổi tập đã xong,
      // hoặc một nhịp watchdog khác đã xin được lock rồi. Ôm lấy sentinel này
      // là RÒ: không còn ai nhả nó, màn hình sáng mãi tới khi đóng tab.
      if (!want || gen !== generation || (sentinel && !sentinel.released)) {
        try {
          fresh.release();
        } catch {
          /* nhả không được thì cũng chẳng làm gì hơn được */
        }
        return;
      }
      sentinel = fresh;
      lockOk = true;
      sentinel.addEventListener('release', () => {
        lockOk = false;
        notify();
        // Không tự xin lại ở đây: watchdog sẽ lo, tránh vòng lặp xin–hỏng–xin
        // khi trình duyệt từ chối liên tục (pin yếu, tab ẩn).
      });
      notify();
    } catch {
      // Bị Permissions-Policy chặn, pin yếu, hoặc tab đang ẩn. Lớp B gánh.
      // Chỉ hạ cờ khi lời xin này vẫn là lời xin đang có hiệu lực — một lời xin
      // hỏng về muộn không được phép xoá sentinel mà lời xin khác vừa lấy được.
      if (gen === generation && !(sentinel && !sentinel.released)) {
        sentinel = null;
        lockOk = false;
        notify();
      }
    }
  }

  function releaseLock() {
    try {
      if (sentinel && !sentinel.released) sentinel.release();
    } catch {
      /* sentinel đã chết rồi thì thôi */
    }
    sentinel = null;
    lockOk = false;
  }

  /* ------------------------------- lớp B ------------------------------- */

  /**
   * Giữ video phát vĩnh viễn: tua ngược trước khi chạm cuối, và nếu vì lý do gì
   * đó nó vẫn dừng được thì phát lại ngay.
   */
  function attachLoopGuard() {
    if (!video || loopGuarded) return;
    loopGuarded = true;
    video.addEventListener('timeupdate', () => {
      const total = video.duration;
      if (!Number.isFinite(total) || total <= 0) return;
      if (total - video.currentTime <= LOOP_SEEK_MARGIN) video.currentTime = LOOP_SEEK_TO;
    });
    // Hai lưới an toàn cuối. Cả hai đều bị chặn bởi `want`, nên disable() —
    // vốn đặt want = false TRƯỚC khi gọi pause() — không bị chúng phát lại.
    video.addEventListener('ended', () => {
      if (want) playVideo({ throttle: true });
    });
    video.addEventListener('pause', () => {
      if (want) playVideo({ throttle: true });
    });
  }

  /**
   * Nạp sẵn video ngay khi mở app, để lúc bấm Bắt đầu thì play() chạy ngay
   * trong cú chạm chứ không phải chờ tải dữ liệu.
   */
  function prepare() {
    if (!video) return;
    attachLoopGuard();
    if (video.getAttribute('src')) return;
    try {
      video.src = pickVideoSource(video);
      video.muted = true;
      video.loop = true;
      video.playsInline = true;
      video.load();
    } catch {
      /* không nạp được thì lúc enable() sẽ thử lại */
    }
  }

  /**
   * ĐỒNG BỘ — không await gì trước lời gọi play().
   * @param {{throttle?: boolean}} [opts] `throttle` cho các lần gọi do sự kiện
   *   'pause'/'ended' kích hoạt: nếu trình duyệt vừa play là pause ngay, ta sẽ
   *   quay cuồng play–pause–play. Chặn tần suất để không đốt CPU và pin.
   */
  function playVideo(opts = {}) {
    if (!video) return;
    if (opts.throttle) {
      const t = now();
      if (t - lastPlayAt < REPLAY_THROTTLE_MS) return;
      lastPlayAt = t;
    } else {
      lastPlayAt = now();
    }
    const gen = generation;
    try {
      prepare();
      video.muted = true;
      video.loop = true;
      const p = video.play();
      // `paused` chuyển false NGAY trong play(); promise chỉ resolve khi khung
      // hình đầu đã chạy. Bám theo `paused` để nhãn không nháy "Không giữ được"
      // một nhịp ở đầu mỗi buổi tập — cùng cách mà watchdog vẫn đang đo.
      videoOk = !video.paused;
      notify();
      if (p && typeof p.then === 'function') {
        p.then(
          () => {
            if (!want || gen !== generation) return;
            videoOk = true;
            notify();
          },
          () => {
            if (!want || gen !== generation) return;
            videoOk = false;
            notify();
          }
        );
      }
    } catch {
      videoOk = false;
      notify();
    }
  }

  function stopVideo() {
    try {
      if (video) video.pause();
    } catch {
      /* kệ */
    }
    videoOk = false;
  }

  /* ----------------------------- watchdog ------------------------------ */

  /** Một nhịp kiểm tra: lớp nào chết thì dựng lại lớp đó. */
  function beat() {
    if (!want) return;
    if (!sentinel || sentinel.released) {
      lockOk = false;
      requestLock();
    }
    if (video && video.paused) {
      videoOk = false;
      playVideo();
    } else if (video) {
      videoOk = !video.paused;
    }
    notify();
  }

  function startWatchdog() {
    if (watchdog !== null) return;
    watchdog = setIntervalFn(beat, WATCHDOG_MS);
  }

  function stopWatchdog() {
    if (watchdog === null) return;
    clearIntervalFn(watchdog);
    watchdog = null;
  }

  /* ------------------------------ công khai ---------------------------- */

  /**
   * Bật giữ màn hình. Gọi trong cú chạm của người dùng.
   * Gọi nhiều lần là an toàn — dùng luôn làm đường "xin lại" khi quay lại app.
   */
  function enable() {
    want = true;
    playVideo(); // đồng bộ trước, phải nằm trong cử chỉ chạm
    requestLock(); // bất đồng bộ, cố tình không await
    startWatchdog();
    notify();
  }

  /** Tắt cả hai lớp và dừng watchdog. */
  function disable() {
    want = false;
    // Sang đời mới: mọi lời xin lock / lời play() đang bay sẽ tự huỷ khi về.
    generation += 1;
    stopWatchdog();
    releaseLock();
    stopVideo();
    notify();
  }

  /**
   * Xin lại sau khi app quay lại từ nền. Không làm gì nếu người dùng đã tắt.
   * Khác enable() ở chỗ: an toàn để gọi từ visibilitychange/pageshow.
   */
  function reacquire() {
    if (!want) return;
    beat();
  }

  return { enable, disable, reacquire, prepare, status, isWanted: () => want };
}
