import test from 'node:test';
import assert from 'node:assert/strict';

import {
  createWakeSaver,
  WATCHDOG_MS,
  LOOP_SEEK_MARGIN,
  LOOP_SEEK_TO,
  REPLAY_THROTTLE_MS,
} from '../src/js/wake.js';
import { TINY_MP4, TINY_WEBM, pickVideoSource } from '../src/js/wake-video.js';
import { fakeVideo, fakeNavigator, fakeClock, flush } from './helpers.mjs';

/** setInterval giả để test tự bấm nhịp watchdog. */
function fakeTimers() {
  let callback = null;
  let period = null;
  let nextId = 0;
  return {
    setIntervalFn: (fn, ms) => {
      callback = fn;
      period = ms;
      return ++nextId;
    },
    clearIntervalFn: () => {
      callback = null;
      period = null;
    },
    beat: () => callback && callback(),
    isRunning: () => callback !== null,
    period: () => period,
  };
}

function setup({ videoOpts = {}, navOpts = {}, noWakeLock = false, noVideo = false } = {}) {
  const video = noVideo ? null : fakeVideo(videoOpts);
  const nav = noWakeLock ? /** @type {any} */ ({}) : fakeNavigator(navOpts);
  const timers = fakeTimers();
  const changes = [];
  const clock = fakeClock(0);
  const wake = createWakeSaver({
    video,
    nav,
    onChange: (s) => changes.push(s),
    setIntervalFn: timers.setIntervalFn,
    clearIntervalFn: timers.clearIntervalFn,
    now: clock.now,
  });
  return { wake, video, nav, timers, changes, clock };
}

/* ------------------------- nguồn video nhúng sẵn ------------------------- */

test('chọn mp4 khi trình duyệt giải mã được H.264, không thì webm', () => {
  assert.equal(pickVideoSource(fakeVideo({ canPlayMp4: true })), TINY_MP4);
  assert.equal(pickVideoSource(fakeVideo({ canPlayMp4: false })), TINY_WEBM);
});

test('cả hai nguồn video đều là data URI nhúng sẵn, không gọi mạng', () => {
  assert.match(TINY_MP4, /^data:video\/mp4;base64,/);
  assert.match(TINY_WEBM, /^data:video\/webm;base64,/);
});

test('prepare nạp sẵn video trước khi cần, chỉ nạp một lần', () => {
  const { wake, video } = setup();
  wake.prepare();
  assert.equal(video.src, TINY_MP4);
  assert.equal(video.loadCalls, 1);
  wake.prepare();
  assert.equal(video.loadCalls, 1, 'gọi lại không được nạp lại');
});

/* --------------------------------- bật ---------------------------------- */

test('enable phát video NGAY LẬP TỨC, không đợi await', () => {
  // Bài test canh cửa sổ cử chỉ chạm của iOS: nếu có await nào chen vào trước
  // video.play() thì iOS coi như hết cử chỉ và chặn phát.
  const { wake, video } = setup();
  wake.enable();
  assert.equal(video.playCalls, 1, 'play() phải được gọi đồng bộ trong enable()');
});

test('enable chạy CẢ HAI lớp cùng lúc, không phải lớp B chỉ dự phòng', async () => {
  // Đây là lỗi cũ: xin được wake lock là return luôn, video không bao giờ chạy.
  // Trên PWA iOS wake lock xin được nhưng vô tác dụng ⇒ màn hình vẫn tắt giữa
  // pha nghỉ dài. Cả hai lớp phải cùng sống.
  const { wake, video } = setup();
  wake.enable();
  await flush();

  const s = wake.status();
  assert.equal(s.lock, true, 'lớp A phải giữ được');
  assert.equal(s.video, true, 'lớp B phải đang phát');
  assert.equal(video.paused, false);
});

test('wake lock bị từ chối thì video vẫn gánh được', async () => {
  const { wake, video } = setup({ navOpts: { grant: false } });
  wake.enable();
  await flush();
  assert.equal(wake.status().lock, false);
  assert.equal(wake.status().video, true);
  assert.equal(wake.status().active, true);
  assert.equal(video.paused, false);
});

test('trình duyệt không có wakeLock API vẫn giữ sáng được bằng video', async () => {
  const { wake } = setup({ noWakeLock: true });
  wake.enable();
  await flush();
  assert.equal(wake.status().lock, false);
  assert.equal(wake.status().active, true);
});

test('video bị chặn phát thì wake lock vẫn gánh được', async () => {
  const { wake } = setup({ videoOpts: { playRejects: true } });
  wake.enable();
  await flush();
  assert.equal(wake.status().video, false);
  assert.equal(wake.status().lock, true);
  assert.equal(wake.status().active, true);
});

test('không có thẻ video cũng không vỡ', async () => {
  const { wake } = setup({ noVideo: true });
  wake.enable();
  await flush();
  assert.equal(wake.status().lock, true);
});

test('cả hai lớp đều hỏng thì báo không giữ được', async () => {
  const { wake } = setup({ navOpts: { grant: false }, videoOpts: { playRejects: true } });
  wake.enable();
  await flush();
  assert.equal(wake.status().active, false);
});

test('enable nhiều lần không xin thêm sentinel mới', async () => {
  const { wake, nav } = setup();
  wake.enable();
  await flush();
  wake.enable();
  wake.enable();
  await flush();
  assert.equal(nav.sentinels.length, 1);
});

/* ---------------------- giữ video phát mãi không dứt --------------------- */

test('video được tua ngược trước khi chạm cuối, không bao giờ kết thúc', async () => {
  // Đo được trên trình duyệt thật: clip ngắn có thuộc tính `loop` vẫn dừng hẳn
  // sau một vòng (paused = true, currentTime = 0). Lớp B chết ⇒ màn hình ngủ
  // giữa pha nghỉ. Nên phải tự tua chứ không tin vào `loop`.
  const { wake, video } = setup({ videoOpts: { duration: 1 } });
  wake.enable();
  await flush();

  video.tick(1 - LOOP_SEEK_MARGIN + 0.01);
  assert.equal(video.currentTime, LOOP_SEEK_TO, 'phải tua ngược về đầu clip');
});

test('còn xa cuối clip thì không tua, để video chạy tự nhiên', async () => {
  const { wake, video } = setup({ videoOpts: { duration: 1 } });
  wake.enable();
  await flush();

  video.tick(0.2);
  assert.equal(video.currentTime, 0.2);
});

test('clip dài 1 tiếng thì không tua vô ích ở đầu', async () => {
  // Ngưỡng đo theo phần CÒN LẠI. Nếu đo theo mốc cố định thì nguồn MP4 đã kéo
  // dài sẽ bị tua ngược liên tục mỗi nửa giây — vô nghĩa và tốn.
  const { wake, video } = setup({ videoOpts: { duration: 3600 } });
  wake.enable();
  await flush();

  video.tick(120);
  assert.equal(video.currentTime, 120, 'mới 2 phút / 60 phút mà đã tua là sai');
});

test('duration chưa biết thì không đụng vào currentTime', async () => {
  const { wake, video } = setup({ videoOpts: { duration: NaN } });
  wake.enable();
  await flush();

  video.tick(5);
  assert.equal(video.currentTime, 5);
});

test('mốc tua nằm gọn trong clip ngắn nhất (WebM 1 giây)', () => {
  assert.ok(LOOP_SEEK_MARGIN > 0 && LOOP_SEEK_MARGIN < 1);
  assert.ok(LOOP_SEEK_TO >= 0 && LOOP_SEEK_TO < 1 - LOOP_SEEK_MARGIN);
});

test('video bị tạm dừng thì phát lại ngay, không đợi hết nhịp watchdog', async () => {
  // Chờ hết một nhịp watchdog là quá lâu — iOS có mức auto-lock 30 giây.
  const { wake, video, clock } = setup();
  wake.enable();
  await flush();

  clock.advance(REPLAY_THROTTLE_MS);
  video.pause(); // iOS ngắt vì cuộc gọi đến, rút tai nghe…
  await flush();

  assert.equal(video.paused, false, 'phải phát lại ngay lập tức');
  assert.equal(video.playCalls, 2);
});

test('play–pause quay cuồng bị chặn tần suất, không đốt pin', async () => {
  // Nếu trình duyệt vừa play là pause ngay (hết dữ liệu, decoder chết), lưới
  // an toàn sẽ tự gọi lại chính nó. Không chặn là vòng lặp vô hạn.
  const { wake, video, clock } = setup();
  wake.enable();
  await flush();
  const before = video.playCalls;

  for (let i = 0; i < 50; i++) {
    video.emit('pause');
    clock.advance(1); // 50 sự kiện dồn trong 50ms
  }
  await flush();

  assert.ok(
    video.playCalls - before <= 1,
    `gọi play ${video.playCalls - before} lần trong 50ms — thiếu chặn tần suất`
  );
});

test('qua hết thời gian chặn thì lại được phát lại', async () => {
  const { wake, video, clock } = setup();
  wake.enable();
  await flush();

  clock.advance(REPLAY_THROTTLE_MS);
  video.emit('pause');
  const after1 = video.playCalls;

  clock.advance(REPLAY_THROTTLE_MS);
  video.emit('pause');

  assert.equal(video.playCalls, after1 + 1);
});

test('video chạy hết clip thì phát lại ngay', async () => {
  const { wake, video, clock } = setup();
  wake.enable();
  await flush();

  clock.advance(REPLAY_THROTTLE_MS);
  video.paused = true;
  video.emit('ended');
  await flush();

  assert.equal(video.paused, false);
});

test('sau khi tắt thì sự kiện pause KHÔNG được phát lại video', async () => {
  const { wake, video } = setup();
  wake.enable();
  await flush();

  wake.disable(); // disable() gọi pause() bên trong
  await flush();

  assert.equal(video.paused, true, 'tắt rồi mà vẫn tự bật lại là sai');
});

test('chỉ gắn một bộ nghe sự kiện dù prepare/enable gọi nhiều lần', () => {
  const { wake, video } = setup();
  wake.prepare();
  wake.enable();
  wake.enable();
  wake.prepare();
  assert.equal(video.listenerCount('timeupdate'), 1);
  assert.equal(video.listenerCount('pause'), 1);
});

/* ------------------------------- watchdog -------------------------------- */

test('nhịp watchdog phải ngắn hơn hẳn mức auto-lock ngắn nhất của iOS (30s)', () => {
  // Đủ dày để một pha nghỉ 1 phút không có khoảng trống nào mà cả hai lớp
  // cùng chết — đúng tình huống người dùng báo lỗi.
  assert.ok(WATCHDOG_MS > 0, 'phải có watchdog');
  assert.ok(WATCHDOG_MS <= 10_000, `WATCHDOG_MS = ${WATCHDOG_MS}, quá thưa`);
  assert.ok(60_000 / WATCHDOG_MS >= 6, 'một pha nghỉ 1 phút phải được kiểm ít nhất 6 lần');
});

test('enable bật watchdog đúng nhịp', () => {
  const { wake, timers } = setup();
  wake.enable();
  assert.equal(timers.isRunning(), true);
  assert.equal(timers.period(), WATCHDOG_MS);
});

test('hệ thống thu hồi wake lock (app xuống nền) → watchdog xin lại', async () => {
  const { wake, nav, timers } = setup();
  wake.enable();
  await flush();
  assert.equal(wake.status().lock, true);

  nav.sentinels[0].revoke(); // iOS thu hồi khi app xuống nền
  assert.equal(wake.status().lock, false);

  timers.beat();
  await flush();

  assert.equal(nav.sentinels.length, 2, 'phải xin sentinel mới');
  assert.equal(wake.status().lock, true);
});

test('video dừng ngầm (không có sự kiện) → watchdog phát lại', async () => {
  const { wake, video, timers } = setup();
  wake.enable();
  await flush();

  video.stall(); // dừng mà trình duyệt không báo gì
  assert.equal(video.paused, true);

  timers.beat();
  await flush();

  assert.equal(video.paused, false);
  assert.equal(video.playCalls, 2);
  assert.equal(wake.status().video, true);
});

test('watchdog không làm gì sau khi đã tắt', async () => {
  const { wake, video, timers } = setup();
  wake.enable();
  await flush();
  const callsBefore = video.playCalls;

  wake.disable();
  timers.beat(); // dù có ai đó gọi nhịp trễ

  assert.equal(video.playCalls, callsBefore);
});

/* --------------------------------- tắt ----------------------------------- */

test('disable nhả wake lock, dừng video và tắt watchdog', async () => {
  const { wake, video, nav, timers } = setup();
  wake.enable();
  await flush();

  wake.disable();
  await flush();

  assert.equal(nav.sentinels[0].released, true);
  assert.equal(video.paused, true);
  assert.equal(timers.isRunning(), false);
  assert.equal(wake.status().active, false);
  assert.equal(wake.isWanted(), false);
});

test('disable khi chưa từng bật cũng không vỡ', () => {
  const { wake } = setup();
  wake.disable();
  assert.equal(wake.status().active, false);
});

test('tắt ngay sau khi bật: lời xin lock về muộn KHÔNG được rò', async () => {
  // Lỗi cũ: requestLock() có await, nên nếu người dùng bấm Tạm dừng (hoặc buổi
  // tập kết thúc) trước lúc promise resolve thì sentinel vẫn được ôm vào sau đó
  // — không còn ai nhả, watchdog cũng đã tắt ⇒ màn hình iPhone không bao giờ
  // ngủ lại cho tới khi đóng tab.
  const { wake, nav, video } = setup();

  wake.enable();
  wake.disable(); // bấm dừng ngay, lock còn đang bay
  await flush();

  const conGiu = nav.sentinels.filter((s) => !s.released);
  assert.equal(conGiu.length, 0, `còn ${conGiu.length} sentinel chưa nhả`);
  assert.equal(wake.status().lock, false, 'nhãn không được báo đang giữ được');
  assert.equal(wake.status().active, false);
  assert.equal(video.paused, true);
  assert.equal(wake.isWanted(), false);
});

test('tắt rồi bật lại ngay: chỉ giữ đúng một lock, và là lock mới', async () => {
  const { wake, nav } = setup();

  wake.enable();
  wake.disable();
  wake.enable(); // đổi ý, bật lại trước khi lời xin đầu về
  await flush();

  const conGiu = nav.sentinels.filter((s) => !s.released);
  assert.equal(conGiu.length, 1, 'phải đúng một lock còn hiệu lực');
  assert.equal(wake.status().lock, true);
});

test('watchdog xin chồng lúc lock đang treo thì lock thừa tự nhả', async () => {
  const { wake, nav, timers } = setup();

  wake.enable();
  timers.beat(); // nhịp watchdog rơi vào lúc lời xin đầu chưa về
  timers.beat();
  await flush();

  const conGiu = nav.sentinels.filter((s) => !s.released);
  assert.equal(conGiu.length, 1, 'chỉ được giữ một lock, phần thừa phải nhả ra');
  assert.equal(wake.status().lock, true);
});

test('nhãn không nháy "Không giữ được" ở nhịp đầu tiên', async () => {
  // play() đặt paused = false NGAY trong lời gọi; promise chỉ resolve sau đó.
  // Trước đây phải chờ promise mới dám báo, nên đầu mỗi buổi tập nhãn hiện
  // "Không giữ được" màu hổ phách một nhịp rồi mới đổi — nhìn như hỏng.
  const { wake, changes } = setup();

  wake.enable(); // chưa flush: vẫn trong cùng một lượt chạy đồng bộ

  assert.equal(wake.status().video, true, 'video đã chạy thì phải báo ngay');
  assert.equal(wake.status().active, true);
  assert.ok(
    changes.every((s) => s.active),
    'không được có lần báo nào nói "không giữ được" ở đầu buổi tập'
  );
});

/* ------------------------ quay lại app từ nền ---------------------------- */

test('reacquire không làm gì nếu người dùng đã tắt giữ sáng', async () => {
  const { wake, video } = setup();
  wake.disable();
  wake.reacquire();
  await flush();
  assert.equal(video.playCalls, 0);
  assert.equal(wake.status().active, false);
});

test('reacquire dựng lại cả hai lớp sau khi app quay lại', async () => {
  const { wake, video, nav } = setup();
  wake.enable();
  await flush();

  // Giả lập app xuống nền: hệ thống thu hồi lock và tạm dừng video.
  nav.sentinels[0].revoke();
  video.pause();

  wake.reacquire();
  await flush();

  assert.equal(wake.status().lock, true);
  assert.equal(wake.status().video, true);
});

/* ------------------------------ báo trạng thái --------------------------- */

test('onChange chỉ báo khi trạng thái thật sự đổi', async () => {
  const { wake, changes, timers } = setup();
  wake.enable();
  await flush();
  const count = changes.length;

  timers.beat(); // mọi thứ vẫn khoẻ
  await flush();

  assert.equal(changes.length, count, 'nhịp watchdog yên ả không được bắn sự kiện');
});

test('onChange báo khi một lớp chết đi', async () => {
  const { wake, nav, changes } = setup();
  wake.enable();
  await flush();
  const count = changes.length;

  nav.sentinels[0].revoke();

  assert.ok(changes.length > count);
  assert.equal(changes.at(-1).lock, false);
});
