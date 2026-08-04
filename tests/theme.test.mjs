import test from 'node:test';
import assert from 'node:assert/strict';

import { THEME, themeOf, describeNext, describeRepSet } from '../src/js/theme.js';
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

/* ------------------- bộ đếm "Rep x/y · Hiệp a/b" ------------------------ */

test('describeRepSet: đang tập thì đếm chính hiệp đang tập', () => {
  const cfg = { reps: 3, sets: 4 };
  const work = { type: PHASE.WORK, rep: 2, set: 3 };
  assert.equal(describeRepSet(work, null, cfg), 'Rep 2/3 · Hiệp 3/4');
});

test('describeRepSet: đang nghỉ giữa hiệp thì đếm hiệp SẮP TỚI', () => {
  // Lỗi cũ: pha nghỉ mang số hiệp vừa xong, nên nghỉ giữa hiệp 1 và 2 hiện
  // "Hiệp 1/4" trong khi dòng ngay dưới ghi "Tiếp theo: Tập · Hiệp 2".
  const cfg = { reps: 3, sets: 4 };
  const rest = { type: PHASE.REST_SET, rep: 1, set: 1 };
  const next = { type: PHASE.WORK, rep: 1, set: 2 };
  assert.equal(describeRepSet(rest, next, cfg), 'Rep 1/3 · Hiệp 2/4');
});

test('describeRepSet: nghỉ giữa rep thì đã đếm sang rep sau', () => {
  const cfg = { reps: 3, sets: 4 };
  const rest = { type: PHASE.REST_REP, rep: 1, set: 4 };
  const next = { type: PHASE.WORK, rep: 2, set: 1 };
  assert.equal(describeRepSet(rest, next, cfg), 'Rep 2/3 · Hiệp 1/4');
});

test('describeRepSet: lúc chuẩn bị đếm hiệp đầu tiên', () => {
  const cfg = { reps: 3, sets: 4 };
  const prep = { type: PHASE.PREP, rep: 1, set: 1 };
  const next = { type: PHASE.WORK, rep: 1, set: 1 };
  assert.equal(describeRepSet(prep, next, cfg), 'Rep 1/3 · Hiệp 1/4');
});

test('describeRepSet: thiếu pha hoặc thiếu cài đặt thì trả chuỗi rỗng', () => {
  assert.equal(describeRepSet(null, null, { reps: 1, sets: 1 }), '');
  assert.equal(describeRepSet({ type: PHASE.WORK, rep: 1, set: 1 }, null, null), '');
});

test('bộ đếm hiệp không bao giờ lùi trong suốt buổi tập', () => {
  // Chạy hết lịch tập thật: số thứ tự hiệp phải chỉ tăng, và luôn khớp với
  // dòng "Tiếp theo" chứ không mâu thuẫn với nó.
  const cfg = { reps: 3, sets: 4, work: 30, restSet: 15, restRep: 60, prep: 10 };
  const s = buildSchedule(cfg);
  let truoc = 0;
  s.phases.forEach((p, i) => {
    const nhan = describeRepSet(p, s.phases[i + 1] || null, cfg);
    const [, rep, set] = /Rep (\d+)\/\d+ · Hiệp (\d+)\/\d+/.exec(nhan);
    const thuTu = (Number(rep) - 1) * cfg.sets + Number(set);
    assert.ok(thuTu >= truoc, `pha ${i} (${p.type}) lùi: "${nhan}"`);
    truoc = thuTu;
  });
  assert.equal(truoc, cfg.reps * cfg.sets, 'hiệp cuối phải là hiệp thứ 12');
});

test('toàn bộ chữ hiển thị là tiếng Việt, không lẫn tiếng Anh', () => {
  const strings = Object.values(THEME).flatMap((t) => [t.label, t.sub]).filter(Boolean);
  for (const s of strings) {
    assert.doesNotMatch(s, /\b(work|rest|prep|done|ready|start|pause)\b/i, `lẫn tiếng Anh: "${s}"`);
  }
});
