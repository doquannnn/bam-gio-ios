import test from 'node:test';
import assert from 'node:assert/strict';

import { THEME, themeOf, describeNext } from '../src/js/theme.js';
import { PHASE, buildSchedule } from '../src/js/schedule.js';

test('mỗi loại pha có một theme riêng', () => {
  for (const type of Object.values(PHASE)) {
    assert.ok(THEME[type], `thiếu theme cho "${type}"`);
    assert.match(THEME[type].color, /^#[0-9A-F]{6}$/i);
    assert.ok(THEME[type].label.length > 0);
  }
});

test('bốn màu pha khác nhau hết, nhìn là phân biệt được', () => {
  const colors = Object.values(PHASE).map((t) => THEME[t].color);
  assert.equal(new Set(colors).size, colors.length);
});

test('themeOf rơi về theme "tập" với pha lạ hoặc null', () => {
  assert.equal(themeOf(null), THEME[PHASE.WORK]);
  assert.equal(themeOf({ type: 'không có thật' }), THEME[PHASE.WORK]);
});

test('themeOf trả đúng theme cho pha thật', () => {
  const s = buildSchedule({ reps: 1, sets: 2, work: 10, restSet: 5, restRep: 0, prep: 3 });
  assert.equal(themeOf(s.phases[0]).label, 'CHUẨN BỊ');
  assert.equal(themeOf(s.phases[1]).label, 'TẬP');
  assert.equal(themeOf(s.phases[2]).sub, 'Nghỉ giữa hiệp');
});

test('describeNext: pha tập có kèm số rep và hiệp', () => {
  assert.equal(
    describeNext({ type: PHASE.WORK, rep: 2, set: 3 }),
    'Tập · Rep 2 · Hiệp 3'
  );
});

test('describeNext: pha nghỉ ghi rõ nghỉ loại nào', () => {
  assert.equal(describeNext({ type: PHASE.REST_SET, rep: 1, set: 1 }), 'Nghỉ giữa hiệp');
  assert.equal(describeNext({ type: PHASE.REST_REP, rep: 1, set: 1 }), 'Nghỉ giữa rep');
});

test('describeNext: hết bài thì báo kết thúc', () => {
  assert.equal(describeNext(null), 'Kết thúc buổi tập');
});

test('toàn bộ chữ hiển thị là tiếng Việt, không lẫn tiếng Anh', () => {
  const strings = Object.values(THEME).flatMap((t) => [t.label, t.sub]).filter(Boolean);
  for (const s of strings) {
    assert.doesNotMatch(s, /\b(work|rest|prep|done|ready|start|pause)\b/i, `lẫn tiếng Anh: "${s}"`);
  }
});
