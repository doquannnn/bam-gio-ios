import test from 'node:test';
import assert from 'node:assert/strict';

import {
  createHoldRepeater,
  HOLD_FIRST_MS,
  HOLD_FASTEST_MS,
} from '../src/js/hold.js';

/**
 * Bộ hẹn giờ giả: giữ hàng đợi timeout để test tua tay, không cần chờ thật.
 * `run()` chạy đúng một timeout đang chờ (chuỗi lặp mỗi lúc chỉ có một cái).
 */
function fakeTimers() {
  let nextId = 1;
  /** @type {Map<number, Function>} */
  const pending = new Map();
  return {
    setTimeoutFn(fn) {
      const id = nextId++;
      pending.set(id, fn);
      return id;
    },
    clearTimeoutFn(id) {
      pending.delete(id);
    },
    /** Chạy hết những timeout đang chờ, tối đa `times` vòng. */
    run(times = 1) {
      for (let i = 0; i < times; i++) {
        const [id, fn] = [...pending.entries()][0] || [];
        if (fn === undefined) return i;
        pending.delete(id);
        fn();
      }
      return times;
    },
    count: () => pending.size,
  };
}

function setup() {
  const timers = fakeTimers();
  let steps = 0;
  const hold = createHoldRepeater({
    step: () => (steps += 1),
    setTimeoutFn: timers.setTimeoutFn,
    clearTimeoutFn: timers.clearTimeoutFn,
  });
  return { hold, timers, steps: () => steps };
}

/* --------------------------- dùng đúng cách ----------------------------- */

test('chạm một cái là bước đúng một bước', () => {
  const { hold, timers, steps } = setup();
  hold.press(1);
  hold.release(1);
  assert.equal(steps(), 1);
  assert.equal(timers.count(), 0, 'nhả tay rồi không được còn hẹn giờ nào');
});

test('giữ lâu thì lặp tiếp, nhả ra là dừng hẳn', () => {
  const { hold, timers, steps } = setup();
  hold.press(1);
  timers.run(5);
  assert.equal(steps(), 6, 'một bước lúc bấm + năm bước lặp');

  hold.release(1);
  assert.equal(timers.count(), 0);
  timers.run(10);
  assert.equal(steps(), 6, 'nhả tay rồi thì không bước thêm nữa');
});

/* ------------------ LỖI CŨ: hai ngón ⇒ chạy mãi không dứt ---------------- */

test('chạm hai ngón cùng lúc rồi nhả cả hai: PHẢI dừng hẳn', () => {
  // Lỗi cũ: mỗi nút chỉ có một biến timer. Ngón thứ hai ghi đè handle, chuỗi
  // hẹn giờ của ngón đầu thành mồ côi và chạy mãi ở nhịp 55ms — nhả cả hai tay
  // rồi con số vẫn tự phi lên tới biên, tải lại trang mới dứt.
  const { hold, timers, steps } = setup();

  hold.press(1);
  hold.press(2); // ngón thứ hai đặt lên cùng nút
  timers.run(3);
  hold.release(1);
  hold.release(2);

  const dungLai = steps();
  assert.equal(timers.count(), 0, 'không được sót chuỗi hẹn giờ mồ côi nào');
  timers.run(50);
  assert.equal(steps(), dungLai, 'nhả cả hai ngón rồi thì con số phải đứng yên');
  assert.equal(hold.isHeld(), false);
});

test('ngón thứ hai không được bước thêm và cũng không mở chuỗi thứ hai', () => {
  const { hold, timers, steps } = setup();
  hold.press(1);
  assert.equal(steps(), 1);
  assert.equal(timers.count(), 1);

  assert.equal(hold.press(2), false, 'press của ngón thứ hai phải bị từ chối');
  assert.equal(steps(), 1, 'ngón thứ hai không được bước thêm');
  assert.equal(timers.count(), 1, 'vẫn chỉ một chuỗi hẹn giờ');
});

test('nhả ngón KHÁC không cắt ngang ngón đang giữ', () => {
  const { hold, timers, steps } = setup();
  hold.press(1);
  hold.release(7); // một ngón khác nhấc lên ở đâu đó
  assert.equal(hold.isHeld(), true);
  timers.run(2);
  assert.ok(steps() > 1, 'ngón đang giữ vẫn phải tiếp tục lặp');

  hold.release(1);
  assert.equal(hold.isHeld(), false);
});

test('pointerId = 0 (chuột) vẫn được coi là đang giữ', () => {
  const { hold, timers } = setup();
  assert.equal(hold.press(0), true);
  assert.equal(hold.isHeld(), true);
  assert.equal(hold.press(0), false, 'không cho giữ chồng lên chính nó');
  hold.release(0);
  assert.equal(hold.isHeld(), false);
  assert.equal(timers.count(), 0);
});

test('stop() dừng vô điều kiện, gọi thừa cũng không vỡ', () => {
  const { hold, timers, steps } = setup();
  hold.press(1);
  hold.stop();
  hold.stop();
  assert.equal(hold.isHeld(), false);
  assert.equal(timers.count(), 0);
  const dungLai = steps();
  timers.run(10);
  assert.equal(steps(), dungLai);
});

/* ------------------------------ tăng tốc -------------------------------- */

test('nhịp lặp co dần nhưng không bao giờ nhanh quá mức đã đặt', () => {
  const delays = [];
  const hold = createHoldRepeater({
    step: () => {},
    setTimeoutFn: (fn, ms) => {
      delays.push(ms);
      return delays.length; // không chạy fn, chỉ ghi lại nhịp đã hẹn
    },
    clearTimeoutFn: () => {},
  });
  hold.press(1);
  assert.equal(delays[0], HOLD_FIRST_MS);

  // tua tay chuỗi lặp bằng cách gọi lại press sau khi stop, kiểm công thức
  const timers = fakeTimers();
  const seen = [];
  const h2 = createHoldRepeater({
    step: () => {},
    setTimeoutFn: (fn, ms) => {
      seen.push(ms);
      return timers.setTimeoutFn(fn);
    },
    clearTimeoutFn: timers.clearTimeoutFn,
  });
  h2.press(1);
  timers.run(40);
  assert.ok(seen.length > 5);
  for (let i = 1; i < seen.length; i++) {
    assert.ok(seen[i] <= seen[i - 1], `nhịp ${i} phải không lớn hơn nhịp trước`);
    assert.ok(seen[i] >= HOLD_FASTEST_MS, `nhịp ${i} = ${seen[i]}ms, nhanh quá mức cho phép`);
  }
  assert.equal(seen.at(-1), HOLD_FASTEST_MS, 'giữ lâu thì phải chạm đúng nhịp nhanh nhất');
});
