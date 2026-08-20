import test from 'node:test';
import assert from 'node:assert/strict';

import { createEngine, STATUS } from '../src/js/engine.js';
import {
  buildActivity,
  deadActivity,
  activityKey,
  isLiveStatus,
} from '../src/js/activity.js';
import { THEME } from '../src/js/theme.js';
import { PHASE } from '../src/js/schedule.js';
import { fakeClock, runFor } from './helpers.mjs';

/** Buổi tập gọn: chuẩn bị 5s, 2 rep × 2 hiệp × 10s, nghỉ hiệp 4s, nghỉ rep 8s. */
const CFG = { reps: 2, sets: 2, work: 10, restSet: 4, restRep: 8, prep: 5 };

function boot(cfg = CFG) {
  const clock = fakeClock();
  const engine = createEngine({ now: clock.now });
  engine.load(cfg);
  return { engine, clock, at: () => buildActivity(engine.snapshot()) };
}

/* ------------------------------ lúc nào thì hiện ------------------------ */

test('chưa bấm gì thì không có gì để hiện ra ngoài', () => {
  const { at } = boot();
  assert.equal(at().live, false);
});

test('đang chạy, đang tạm dừng và đã xong đều đáng hiện', () => {
  const { engine, clock, at } = boot();
  engine.start();
  assert.equal(at().live, true);

  runFor(engine, clock, 2000);
  engine.pause();
  assert.equal(at().live, true);
  assert.equal(at().paused, true);

  engine.start(); // tạm dừng thì sync() không chạy, phải cho nó chạy lại đã
  runFor(engine, clock, 90_000);
  assert.equal(at().status, STATUS.DONE);
  assert.equal(at().live, true);
});

test('đặt lại về mốc 0 thì thẻ tắt hẳn', () => {
  const { engine, clock, at } = boot();
  engine.start();
  runFor(engine, clock, 3000);
  engine.reset();
  assert.equal(at().live, false);
});

test('snapshot null không làm vỡ gì — trả về thẻ chết', () => {
  const a = buildActivity(null);
  assert.equal(a.live, false);
  assert.deepEqual(a, deadActivity());
});

/* -------------------------------- nội dung ------------------------------ */

test('pha chuẩn bị: nhãn, màu và pha kế tiếp đều đúng', () => {
  const { engine, at } = boot();
  engine.start();
  const a = at();
  assert.equal(a.kind, PHASE.PREP);
  assert.equal(a.title, THEME[PHASE.PREP].label);
  assert.equal(a.color, THEME[PHASE.PREP].color);
  assert.equal(a.counter, '0:05');
  assert.equal(a.next, 'Tập · Rep 1 · Hiệp 1');
});

test('vào hiệp tập thì đổi sang màu và nhãn của pha tập', () => {
  const { engine, clock, at } = boot();
  engine.start();
  runFor(engine, clock, 5500); // qua hết 5s chuẩn bị
  const a = at();
  assert.equal(a.kind, PHASE.WORK);
  assert.equal(a.title, 'TẬP');
  assert.equal(a.color, THEME[PHASE.WORK].color);
  assert.equal(a.repset, 'Rep 1/2 · Hiệp 1/2');
});

test('lúc nghỉ giữa hiệp, dòng rep/hiệp chỉ tới hiệp SẮP làm', () => {
  // Pha nghỉ mang số của hiệp vừa xong, nhưng người tập cần biết mình sắp vào
  // hiệp nào — nếu không thì dòng "Tiếp theo" và dòng rep/hiệp đá nhau.
  const { engine, clock, at } = boot();
  engine.start();
  runFor(engine, clock, 15_500); // 5s chuẩn bị + 10s hiệp 1 ⇒ đang nghỉ hiệp
  const a = at();
  assert.equal(a.kind, PHASE.REST_SET);
  assert.equal(a.repset, 'Rep 1/2 · Hiệp 2/2');
  assert.equal(a.next, 'Tập · Rep 1 · Hiệp 2');
});

test('xong buổi tập: nhãn hoàn thành, đồng hồ là tổng thời gian, tiến độ đầy', () => {
  const { engine, clock, at } = boot();
  engine.start();
  runFor(engine, clock, 120_000);
  const a = at();
  assert.equal(a.done, true);
  assert.equal(a.title, THEME.done.label);
  assert.equal(a.progress, 1);
  assert.equal(a.sessionProgress, 1);
  // 5 + (10+4+10) + 8 + (10+4+10) = 61 giây
  assert.equal(a.counter, '1:01');
  assert.match(a.subtitle, /^4 hiệp · 1:01$/);
});

/* --------------------------- khung expanded hẹp ------------------------- */

test('ô hẹp dùng bản rút gọn: bỏ chữ, giữ số', () => {
  const { engine, clock, at } = boot();
  engine.start();
  runFor(engine, clock, 5500); // vào hiệp tập
  const a = at();
  assert.equal(a.repset, 'Rep 1/2 · Hiệp 1/2');
  assert.equal(a.repsetShort, '1/2 · 1/2');
  assert.equal(a.next, 'Nghỉ giữa hiệp');
  assert.equal(a.nextShort, 'Nghỉ hiệp');
});

test('bản rút gọn và bản đầy đủ không bao giờ nói khác số nhau', () => {
  // Luật "pha nghỉ thì đếm theo hiệp SẮP tới" nằm ở countedPhase(). Nếu có ai
  // chép nó ra chỗ thứ hai thì test này đỏ.
  const { engine, clock, at } = boot();
  engine.start();
  for (let i = 0; i < 70; i++) {
    runFor(engine, clock, 1000);
    const a = at();
    if (!a.repset) continue;
    const numbers = a.repset.replace(/Rep |Hiệp /g, '');
    assert.equal(a.repsetShort, numbers, `lệch ở pha "${a.title}"`);
  }
});

test('pha cuối cùng thì "tiếp theo" là kết thúc buổi tập', () => {
  const { engine, clock, at } = boot();
  engine.start();
  runFor(engine, clock, 55_000); // 61s tổng ⇒ đang ở hiệp cuối
  const a = at();
  assert.equal(a.nextShort, 'Kết thúc');
  assert.equal(a.next, 'Kết thúc buổi tập');
});

test('xong rồi thì hai ô hẹp trống, view tự thay bằng gạch ngang', () => {
  const { engine, clock, at } = boot();
  engine.start();
  runFor(engine, clock, 120_000);
  assert.equal(at().repsetShort, '');
  assert.equal(at().nextShort, '');
});

/* ------------------------------- tiến độ -------------------------------- */

test('thanh tiến độ ĐẦY DẦN chứ không vơi đi', () => {
  // engine trả phaseFraction là phần CÒN LẠI (vòng tròn vơi dần). Thẻ Live
  // Activity thì phải chạy ngược lại. Lộn dấu ở đây là thanh chạy giật lùi.
  const { engine, clock, at } = boot();
  engine.start();
  assert.ok(at().progress < 0.05, 'đầu pha phải gần 0');

  runFor(engine, clock, 2500); // 2,5s trên tổng 5s chuẩn bị
  const mid = at().progress;
  assert.ok(mid > 0.45 && mid < 0.55, `giữa pha phải quanh 0,5 — đang là ${mid}`);

  runFor(engine, clock, 2000);
  assert.ok(at().progress > 0.85, 'cuối pha phải gần 1');
});

test('tiến độ cả buổi và số còn lại khớp với đồng hồ thực', () => {
  const { engine, clock, at } = boot();
  engine.start();
  runFor(engine, clock, 30_000);
  const a = at();
  assert.equal(a.sessionDone, '0:30');
  assert.equal(a.sessionLeft, '0:31'); // tổng 61s
  assert.ok(Math.abs(a.sessionProgress - 30 / 61) < 0.01);
});

/* ------------------------------ ba giây cuối ---------------------------- */

test('ba giây cuối của pha thì bật cờ gấp', () => {
  const { engine, clock, at } = boot();
  engine.start();
  assert.equal(at().urgent, false);
  runFor(engine, clock, 2500); // còn 2,5s ⇒ ceil = 3
  assert.equal(at().urgent, true);
});

test('tạm dừng thì không còn gấp nữa — không có gì đang đếm cả', () => {
  const { engine, clock, at } = boot();
  engine.start();
  runFor(engine, clock, 2500);
  assert.equal(at().urgent, true);
  engine.pause();
  assert.equal(at().urgent, false);
});

/* ------------------------------ khung minimal --------------------------- */

test('khung minimal: dưới 1 phút là số trần, từ 1 phút là m:ss', () => {
  const { engine, at } = boot({ ...CFG, prep: 30 });
  engine.start();
  assert.equal(at().minimal, '30');
  assert.equal(at().counter, '0:30');

  const long = boot({ ...CFG, prep: 90 });
  long.engine.start();
  assert.equal(long.at().minimal, '1:30');
});

test('xong rồi thì khung minimal là dấu tích, không phải số 0', () => {
  const { engine, clock, at } = boot();
  engine.start();
  runFor(engine, clock, 120_000);
  assert.equal(at().minimal, '✓');
});

/* -------------------------------- chữ ký -------------------------------- */

test('chữ ký đổi khi giây đổi', () => {
  const { engine, clock, at } = boot();
  engine.start();
  const first = activityKey(at());
  runFor(engine, clock, 1000);
  assert.notEqual(activityKey(at()), first);
});

test('chữ ký KHÔNG đổi khi chỉ có thanh tiến độ nhích trong cùng một giây', () => {
  // Đây là toàn bộ lý do chữ ký tồn tại: vòng vẽ chạy 10 lần/giây, mà chữ chỉ
  // đổi 1 lần/giây. Nhét progress vào chữ ký là cái cổng chặn thành vô dụng.
  const { engine, clock, at } = boot();
  engine.start();
  runFor(engine, clock, 100);
  const before = at();
  const key = activityKey(before);
  runFor(engine, clock, 300);
  const after = at();
  assert.equal(activityKey(after), key, 'chữ ký không được đổi');
  assert.notEqual(after.progress, before.progress, 'nhưng tiến độ thì phải nhích');
});

test('chữ ký phân biệt được đang chạy với đang tạm dừng', () => {
  const { engine, clock, at } = boot();
  engine.start();
  runFor(engine, clock, 1000);
  const running = activityKey(at());
  engine.pause();
  assert.notEqual(activityKey(at()), running);
});

/* ------------------------------- biên hiếm ------------------------------ */

test('lịch tập rỗng không làm vỡ gì', () => {
  const engine = createEngine({ now: fakeClock().now });
  engine.load({ reps: 1, sets: 1, work: 0, restSet: 0, restRep: 0, prep: 0 });
  const a = buildActivity(engine.snapshot());
  assert.equal(a.live, false);
  assert.ok(Number.isFinite(a.progress));
  assert.ok(Number.isFinite(a.sessionProgress));
});

test('mọi tỉ lệ luôn nằm trong khoảng 0..1', () => {
  const { engine, clock, at } = boot();
  engine.start();
  for (let i = 0; i < 80; i++) {
    runFor(engine, clock, 1000);
    const a = at();
    assert.ok(a.progress >= 0 && a.progress <= 1, `progress = ${a.progress}`);
    assert.ok(a.sessionProgress >= 0 && a.sessionProgress <= 1);
  }
});

/* ------------------------- một nguồn sự thật duy nhất -------------------- */

test('isLiveStatus và thẻ luôn nói cùng một điều', () => {
  // app.js dựa vào isLiveStatus để quyết định rời màn hình đếm giờ có được xoá
  // buổi tập không, còn thẻ dựa vào activity.live để quyết định hiện hay ẩn.
  // Lệch nhau là ra cảnh buổi tập bị xoá mà thẻ vẫn còn đó.
  const { engine, clock } = boot();
  const seen = new Set();
  const check = () => {
    const snap = engine.snapshot();
    seen.add(snap.status);
    assert.equal(
      buildActivity(snap).live,
      isLiveStatus(snap.status),
      `lệch nhau ở trạng thái "${snap.status}"`
    );
  };

  check(); // ready
  engine.start();
  check(); // running
  runFor(engine, clock, 2000);
  engine.pause();
  check(); // paused
  engine.start();
  runFor(engine, clock, 120_000);
  check(); // done
  engine.reset();
  check(); // về lại ready

  assert.deepEqual([...seen].sort(), ['done', 'paused', 'ready', 'running']);
});

test('chỉ mỗi READY là trạng thái không đáng giữ', () => {
  assert.equal(isLiveStatus(STATUS.READY), false);
  assert.equal(isLiveStatus(STATUS.RUNNING), true);
  assert.equal(isLiveStatus(STATUS.PAUSED), true);
  assert.equal(isLiveStatus(STATUS.DONE), true);
  assert.equal(isLiveStatus('trạng thái lạ'), false);
});
