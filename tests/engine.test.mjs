import test from 'node:test';
import assert from 'node:assert/strict';

import { createEngine, STATUS } from '../src/js/engine.js';
import { buildSchedule, phaseIndexAt } from '../src/js/schedule.js';
import { fakeClock, recordEvents, runFor } from './helpers.mjs';

/** Một hiệp 5 giây, không chuẩn bị, không nghỉ. */
const ONE_PHASE = { reps: 1, sets: 1, work: 5, restSet: 0, restRep: 0, prep: 0 };
/** work 5s → nghỉ 5s → work 5s, tổng 15s. */
const THREE_PHASES = { reps: 1, sets: 2, work: 5, restSet: 5, restRep: 0, prep: 0 };

function setup(cfg = ONE_PHASE) {
  const clock = fakeClock();
  const engine = createEngine({ now: clock.now });
  const log = recordEvents(engine);
  engine.load(cfg);
  return { clock, engine, log };
}

/* ------------------------------- trạng thái ------------------------------ */

test('sau load: sẵn sàng ở mốc 0', () => {
  const { engine } = setup();
  const s = engine.snapshot();
  assert.equal(s.status, STATUS.READY);
  assert.equal(s.elapsedMs, 0);
  assert.equal(s.phaseIndex, 0);
  assert.equal(s.totalMs, 5000);
});

test('start chuyển sang running và báo pha đầu tiên', () => {
  const { engine, log } = setup();
  engine.start();
  assert.equal(engine.snapshot().status, STATUS.RUNNING);
  assert.deepEqual(log.phase, [0], 'phải bíp đúng một lần cho pha mở màn');
});

test('start hai lần liên tiếp không báo pha thêm lần nữa', () => {
  const { engine, log } = setup();
  engine.start();
  engine.start();
  assert.deepEqual(log.phase, [0]);
});

test('start không có tác dụng khi đã xong', () => {
  const { engine, clock } = setup();
  engine.start();
  clock.advance(5000);
  engine.sync();
  assert.equal(engine.snapshot().status, STATUS.DONE);
  engine.start();
  assert.equal(engine.snapshot().status, STATUS.DONE);
});

/* -------------------------------- đếm giờ -------------------------------- */

test('sync tính lại giờ từ đồng hồ thực', () => {
  const { engine, clock } = setup();
  engine.start();
  clock.advance(1234);
  engine.sync();
  assert.equal(engine.snapshot().elapsedMs, 1234);
});

test('màn hình tắt / app xuống nền: một lần sync vẫn ra đúng giờ', () => {
  // Đây là bài test bảo vệ cách tính giờ. Nếu ai đó đổi engine sang kiểu cộng
  // dồn `elapsed += 100` mỗi tick thì bài này sẽ đỏ, vì suốt 200 giây không có
  // tick nào chạy — hệ điều hành đã bóp setInterval khi app ở nền.
  const cfg = { reps: 3, sets: 4, work: 30, restSet: 15, restRep: 60, prep: 10 };
  const { engine, clock, log } = setup(cfg);
  engine.start();
  log.phase.length = 0;

  clock.advance(200_000); // 200 giây không có một tick nào
  engine.sync();

  const s = engine.snapshot();
  assert.equal(s.elapsedMs, 200_000);
  assert.equal(s.phaseIndex, phaseIndexAt(buildSchedule(cfg), 200_000));
  assert.equal(log.phase.length, 1, 'chỉ báo pha đang đứng, không dội lại các pha đã lướt qua');
});

test('không bao giờ vượt quá tổng thời gian', () => {
  const { engine, clock } = setup();
  engine.start();
  clock.advance(999_999);
  engine.sync();
  const s = engine.snapshot();
  assert.equal(s.elapsedMs, s.totalMs);
  assert.equal(s.totalRemainMs, 0);
  assert.equal(s.totalFraction, 1);
});

/* ------------------------------ bíp đếm ngược ---------------------------- */

test('bíp đúng 3-2-1, mỗi giây một lần', () => {
  const { engine, clock, log } = setup(ONE_PHASE);
  engine.start();
  runFor(engine, clock, 5000);
  assert.deepEqual(log.countdown, [3, 2, 1]);
});

test('mỗi pha có bộ đếm ngược riêng', () => {
  const { engine, clock, log } = setup(THREE_PHASES);
  engine.start();
  runFor(engine, clock, 15_000);
  assert.deepEqual(log.countdown, [3, 2, 1, 3, 2, 1, 3, 2, 1]);
  assert.deepEqual(log.phase, [0, 1, 2], 'báo pha đúng một lần mỗi lần chuyển');
});

test('chuyển pha xảy ra đúng tại mốc giao', () => {
  const { engine, clock, log } = setup(THREE_PHASES);
  engine.start();
  clock.advance(4999);
  engine.sync();
  assert.deepEqual(log.phase, [0]);
  clock.advance(1);
  engine.sync();
  assert.deepEqual(log.phase, [0, 1]);
});

/* ------------------------------ tạm dừng --------------------------------- */

test('pause chốt giờ và không đếm tiếp', () => {
  const { engine, clock } = setup();
  engine.start();
  clock.advance(2000);
  engine.sync();
  engine.pause();

  clock.advance(60_000); // đi pha cà phê
  engine.sync();

  const s = engine.snapshot();
  assert.equal(s.status, STATUS.PAUSED);
  assert.equal(s.elapsedMs, 2000);
});

test('resume chạy tiếp từ chỗ dừng, không nuốt cũng không cộng thêm', () => {
  const { engine, clock } = setup();
  engine.start();
  clock.advance(2000);
  engine.sync();
  engine.pause();
  clock.advance(60_000);

  engine.start(); // tiếp tục
  clock.advance(1000);
  engine.sync();

  assert.equal(engine.snapshot().elapsedMs, 3000);
});

test('resume không bíp lại pha đang dở', () => {
  const { engine, clock, log } = setup();
  engine.start();
  clock.advance(1000);
  engine.sync();
  engine.pause();
  log.phase.length = 0;
  engine.start();
  assert.deepEqual(log.phase, []);
});

test('tạm dừng rồi chạy tiếp trong 3 giây cuối KHÔNG bíp lại giây đó', () => {
  // Lỗi cũ: start() xoá khoá chống bíp trùng kể cả khi chỉ là chạy tiếp, nên
  // đếm ngược nghe thành 3-2-2-1.
  const { engine, clock, log } = setup(); // một pha 5 giây
  engine.start();
  clock.advance(3000);
  engine.sync(); // còn 2s → bíp "2"
  assert.deepEqual(log.countdown, [2]);

  engine.pause();
  engine.start();
  engine.sync(); // cùng mốc thời gian, vừa chạy tiếp

  assert.deepEqual(log.countdown, [2], 'không được kêu lại tiếng bíp của giây 2');
});

/* ------------- pause phải chốt luôn PHA, không chỉ chốt giờ -------------- */

test('pause chốt luôn pha: bấm dừng sau khi đã qua ranh giới pha', () => {
  // Lỗi cũ: pause() cập nhật elapsed nhưng để nguyên phaseIndex của nhịp vẽ
  // trước. sync() lại từ chối chạy khi không RUNNING, nên màn hình ĐÓNG BĂNG ở
  // pha cũ suốt lúc tạm dừng: sai nhãn pha, sai Rep/Hiệp, số lớn hiện 0.
  const { engine, clock } = setup(THREE_PHASES); // work 0–5s | rest 5–10s | work 10–15s
  engine.start();
  clock.advance(4900);
  engine.sync(); // nhịp vẽ cuối cùng, vẫn đang ở pha 0

  clock.advance(150); // 5.05s — đã qua ranh giới, nhịp vẽ kế chưa kịp chạy
  engine.pause(); // ngón tay bấm "Tạm dừng" đúng khe này

  const s = engine.snapshot();
  assert.equal(s.phaseIndex, 1, 'phải nhận ra đã sang pha nghỉ');
  assert.equal(s.phase.type, 'restSet');
  assert.equal(s.phaseRemainMs, 4950);
  assert.ok(s.phaseFraction > 0.9, 'vòng tròn phải gần đầy, không phải rỗng');
});

test('pause chốt pha kể cả khi vòng lặp vẽ bị treo lâu (màn hình tắt)', () => {
  const { engine, clock } = setup(THREE_PHASES);
  engine.start();
  clock.advance(1000);
  engine.sync();

  clock.advance(11_000); // 12s — màn hình tắt, setInterval bị throttle
  engine.pause();

  const s = engine.snapshot();
  assert.equal(s.elapsedMs, 12_000);
  assert.equal(s.phaseIndex, 2, 'phải nhảy thẳng tới pha đang thực sự diễn ra');
  assert.equal(s.phaseRemainMs, 3000);
});

test('pause không bắn sự kiện pha (không kêu chuông lúc bấm dừng)', () => {
  const { engine, clock, log } = setup(THREE_PHASES);
  engine.start();
  clock.advance(1000);
  engine.sync();
  log.phase.length = 0;

  clock.advance(11_000);
  engine.pause();

  assert.deepEqual(log.phase, [], 'đổi pha ngầm lúc tạm dừng thì không được báo');
});

test('bấm dừng sau khi đã qua vạch đích thì tính là hoàn thành', () => {
  const { engine, clock, log } = setup(THREE_PHASES); // tổng 15s
  engine.start();
  clock.advance(14_900);
  engine.sync();

  clock.advance(200); // 15.1s — đã hết bài, nhịp vẽ kế chưa chạy
  engine.pause();

  assert.equal(engine.snapshot().status, STATUS.DONE);
  assert.equal(engine.snapshot().elapsedMs, 15_000);
  assert.equal(log.done, 1);
});

/* -------------------------------- bỏ qua --------------------------------- */

test('skip nhảy tới đầu pha kế tiếp', () => {
  const { engine, clock, log } = setup(THREE_PHASES);
  engine.start();
  clock.advance(1000);
  engine.sync();

  engine.skip();

  const s = engine.snapshot();
  assert.equal(s.elapsedMs, 5000);
  assert.equal(s.phaseIndex, 1);
  assert.deepEqual(log.phase, [0, 1]);
});

test('skip ở pha cuối thì kết thúc buổi tập', () => {
  const { engine, clock, log } = setup(THREE_PHASES);
  engine.start();
  clock.advance(11_000); // đang ở pha cuối
  engine.sync();

  engine.skip();

  assert.equal(engine.snapshot().status, STATUS.DONE);
  assert.equal(log.done, 1);
});

test('skip xong vẫn chạy tiếp bình thường', () => {
  const { engine, clock } = setup(THREE_PHASES);
  engine.start();
  engine.skip();
  clock.advance(2000);
  engine.sync();
  assert.equal(engine.snapshot().elapsedMs, 7000);
  assert.equal(engine.snapshot().status, STATUS.RUNNING);
});

test('skip không có tác dụng khi chưa chạy', () => {
  const { engine } = setup();
  engine.skip();
  assert.equal(engine.snapshot().status, STATUS.READY);
  assert.equal(engine.snapshot().elapsedMs, 0);
});

test('skip khi đang tạm dừng vẫn nhảy pha', () => {
  const { engine, clock } = setup(THREE_PHASES);
  engine.start();
  clock.advance(1000);
  engine.sync();
  engine.pause();
  engine.skip();
  assert.equal(engine.snapshot().elapsedMs, 5000);
});

/* ------------------------- đặt lại / tập lại / xong ---------------------- */

test('reset đưa về mốc 0 và trạng thái sẵn sàng', () => {
  const { engine, clock } = setup();
  engine.start();
  clock.advance(3000);
  engine.sync();

  engine.reset();

  const s = engine.snapshot();
  assert.equal(s.status, STATUS.READY);
  assert.equal(s.elapsedMs, 0);
  assert.equal(s.phaseIndex, 0);
});

test('reset xong bấm chạy lại thì đếm từ đầu', () => {
  const { engine, clock } = setup();
  engine.start();
  clock.advance(3000);
  engine.sync();
  engine.reset();
  engine.start();
  clock.advance(1000);
  engine.sync();
  assert.equal(engine.snapshot().elapsedMs, 1000);
});

test('restart chạy lại từ đầu và bíp pha mở màn', () => {
  const { engine, clock, log } = setup();
  engine.start();
  clock.advance(3000);
  engine.sync();
  log.phase.length = 0;

  engine.restart();

  assert.equal(engine.snapshot().status, STATUS.RUNNING);
  assert.equal(engine.snapshot().elapsedMs, 0);
  assert.deepEqual(log.phase, [0]);
});

test('chạy hết thì báo done đúng một lần', () => {
  const { engine, clock, log } = setup();
  engine.start();
  clock.advance(5000);
  engine.sync();

  assert.equal(log.done, 1);
  assert.equal(engine.snapshot().status, STATUS.DONE);

  clock.advance(10_000);
  engine.sync();
  engine.sync();
  assert.equal(log.done, 1, 'sync sau khi xong không được báo lại');
});

/* ------------------------------- snapshot -------------------------------- */

test('snapshot mô tả đúng pha hiện tại và pha kế tiếp', () => {
  const { engine, clock } = setup(THREE_PHASES);
  engine.start();
  clock.advance(2000);
  engine.sync();

  const s = engine.snapshot();
  assert.equal(s.phase.type, 'work');
  assert.equal(s.nextPhase.type, 'restSet');
  assert.equal(s.phaseRemainMs, 3000);
  assert.equal(s.phaseFraction, 0.6);
  assert.equal(s.totalRemainMs, 13_000);
  assert.ok(Math.abs(s.totalFraction - 2 / 15) < 1e-9);
});

test('snapshot ở pha cuối có nextPhase = null', () => {
  const { engine, clock } = setup(THREE_PHASES);
  engine.start();
  clock.advance(11_000);
  engine.sync();
  assert.equal(engine.snapshot().nextPhase, null);
});

test('snapshot trả object mới mỗi lần, không chia sẻ tham chiếu', () => {
  const { engine } = setup();
  assert.notEqual(engine.snapshot(), engine.snapshot());
});

test('snapshot mang theo cài đặt đã dùng để dựng lịch', () => {
  const { engine } = setup(THREE_PHASES);
  assert.equal(engine.snapshot().cfg.work, 5);
  assert.equal(engine.snapshot().cfg.sets, 2);
});

/* -------------------------------- sự kiện -------------------------------- */

test('huỷ đăng ký thì không nhận sự kiện nữa', () => {
  const clock = fakeClock();
  const engine = createEngine({ now: clock.now });
  let count = 0;
  const off = engine.on('change', () => (count += 1));
  engine.load(ONE_PHASE);
  const afterLoad = count;
  assert.ok(afterLoad > 0);

  off();
  engine.start();
  clock.advance(1000);
  engine.sync();
  assert.equal(count, afterLoad);
});

test('load lại cài đặt mới thì dựng lại lịch', () => {
  const { engine } = setup(ONE_PHASE);
  assert.equal(engine.snapshot().totalMs, 5000);
  engine.load(THREE_PHASES);
  assert.equal(engine.snapshot().totalMs, 15_000);
  assert.equal(engine.snapshot().status, STATUS.READY);
});

test('getSchedule trả lịch đang dùng', () => {
  const { engine } = setup(THREE_PHASES);
  const s = engine.getSchedule();
  assert.equal(s.phases.length, 3);
  assert.equal(s.totalMs, 15_000);
});
