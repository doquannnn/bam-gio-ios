import test from 'node:test';
import assert from 'node:assert/strict';

import { clamp, fmt, fmtRemainMs, fmtElapsedMs, parseCount } from '../src/js/format.js';

test('clamp giữ giá trị trong biên', () => {
  assert.equal(clamp(5, 1, 10), 5);
  assert.equal(clamp(-3, 1, 10), 1);
  assert.equal(clamp(99, 1, 10), 10);
  assert.equal(clamp(1, 1, 1), 1);
});

test('fmt: dưới 1 giờ ra "m:ss"', () => {
  assert.equal(fmt(0), '0:00');
  assert.equal(fmt(5), '0:05');
  assert.equal(fmt(59), '0:59');
  assert.equal(fmt(60), '1:00');
  assert.equal(fmt(61), '1:01');
  assert.equal(fmt(600), '10:00');
  assert.equal(fmt(3599), '59:59');
});

test('fmt: từ 1 giờ trở lên ra "h:mm:ss"', () => {
  assert.equal(fmt(3600), '1:00:00');
  assert.equal(fmt(3661), '1:01:01');
  assert.equal(fmt(7325), '2:02:05');
});

test('fmt: đầu vào rác không làm vỡ', () => {
  assert.equal(fmt(-10), '0:00');
  assert.equal(fmt(NaN), '0:00');
  assert.equal(fmt(Infinity), '0:00');
  assert.equal(fmt(undefined), '0:00');
});

test('fmt làm tròn về giây gần nhất', () => {
  assert.equal(fmt(59.4), '0:59');
  assert.equal(fmt(59.6), '1:00');
});

test('fmtRemainMs làm tròn LÊN — còn 1ms vẫn phải hiện 1 giây', () => {
  assert.equal(fmtRemainMs(0), '0:00');
  assert.equal(fmtRemainMs(1), '0:01');
  assert.equal(fmtRemainMs(999), '0:01');
  assert.equal(fmtRemainMs(1000), '0:01');
  assert.equal(fmtRemainMs(1001), '0:02');
  assert.equal(fmtRemainMs(-500), '0:00');
});

test('fmtElapsedMs làm tròn XUỐNG — chạy 0.9s vẫn là 0 giây', () => {
  assert.equal(fmtElapsedMs(0), '0:00');
  assert.equal(fmtElapsedMs(999), '0:00');
  assert.equal(fmtElapsedMs(1000), '0:01');
  assert.equal(fmtElapsedMs(1999), '0:01');
  assert.equal(fmtElapsedMs(-5), '0:00');
});

test('parseCount đọc số người dùng gõ, rác thì trả null', () => {
  assert.equal(parseCount('12'), 12);
  assert.equal(parseCount('007'), 7);
  assert.equal(parseCount('1a2'), 12);
  assert.equal(parseCount(''), null);
  assert.equal(parseCount('abc'), null);
  assert.equal(parseCount('  '), null);
});
