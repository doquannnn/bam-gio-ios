import test from 'node:test';
import assert from 'node:assert/strict';

import {
  PHASE,
  DEFAULTS,
  LIMITS,
  sanitizeConfig,
  buildSchedule,
  phaseIndexAt,
  totalSets,
  describeStructure,
} from '../src/js/schedule.js';

/** Chuỗi loại pha, cho dễ đọc khi so sánh. */
const types = (schedule) => schedule.phases.map((p) => p.type).join(',');

test('sanitizeConfig trả mặc định khi không có gì', () => {
  assert.deepEqual(sanitizeConfig(undefined), DEFAULTS);
  assert.deepEqual(sanitizeConfig(null), DEFAULTS);
  assert.deepEqual(sanitizeConfig({}), DEFAULTS);
});

test('sanitizeConfig kẹp giá trị ngoài biên', () => {
  const c = sanitizeConfig({ reps: 0, sets: 1000, work: -5, prep: 9999 });
  assert.equal(c.reps, LIMITS.reps.min);
  assert.equal(c.sets, LIMITS.sets.max);
  assert.equal(c.work, LIMITS.work.min);
  assert.equal(c.prep, LIMITS.prep.max);
});

test('sanitizeConfig bỏ qua giá trị không phải số', () => {
  const c = sanitizeConfig({ reps: '5', sets: null, work: NaN, restSet: Infinity });
  assert.equal(c.reps, DEFAULTS.reps);
  assert.equal(c.sets, DEFAULTS.sets);
  assert.equal(c.work, DEFAULTS.work);
  assert.equal(c.restSet, DEFAULTS.restSet);
});

test('sanitizeConfig không đụng vào object gốc', () => {
  const raw = { reps: 500 };
  sanitizeConfig(raw);
  assert.equal(raw.reps, 500);
});

test('buildSchedule dựng đúng thứ tự pha lồng nhau', () => {
  const s = buildSchedule({ reps: 2, sets: 2, work: 10, restSet: 5, restRep: 20, prep: 3 });
  assert.equal(
    types(s),
    ['prep', 'work', 'restSet', 'work', 'restRep', 'work', 'restSet', 'work'].join(',')
  );
});

test('buildSchedule: prep = 0 thì không có pha chuẩn bị', () => {
  const s = buildSchedule({ reps: 1, sets: 1, work: 10, restSet: 5, restRep: 5, prep: 0 });
  assert.equal(types(s), 'work');
});

test('buildSchedule: sets = 1 thì không có nghỉ giữa hiệp', () => {
  const s = buildSchedule({ reps: 2, sets: 1, work: 10, restSet: 30, restRep: 20, prep: 0 });
  assert.equal(types(s), 'work,restRep,work');
});

test('buildSchedule: reps = 1 thì không có nghỉ giữa rep', () => {
  const s = buildSchedule({ reps: 1, sets: 2, work: 10, restSet: 5, restRep: 60, prep: 0 });
  assert.equal(types(s), 'work,restSet,work');
});

test('buildSchedule: thời gian nghỉ = 0 thì bỏ hẳn pha, không tạo pha rỗng', () => {
  const s = buildSchedule({ reps: 2, sets: 2, work: 10, restSet: 0, restRep: 0, prep: 0 });
  assert.equal(types(s), 'work,work,work,work');
  assert.ok(s.phases.every((p) => p.durMs > 0));
});

test('buildSchedule: các pha nối liền nhau, không hở không chồng', () => {
  const s = buildSchedule({ reps: 3, sets: 4, work: 30, restSet: 15, restRep: 60, prep: 10 });
  assert.equal(s.phases[0].startMs, 0);
  for (let i = 1; i < s.phases.length; i++) {
    assert.equal(s.phases[i].startMs, s.phases[i - 1].endMs, `hở ở pha ${i}`);
  }
  assert.equal(s.phases.at(-1).endMs, s.totalMs);
});

test('buildSchedule: totalMs bằng tổng độ dài các pha', () => {
  const s = buildSchedule(DEFAULTS);
  const sum = s.phases.reduce((acc, p) => acc + p.durMs, 0);
  assert.equal(s.totalMs, sum);
});

test('buildSchedule: tổng thời gian đúng với con số tính tay', () => {
  // 10s chuẩn bị + 3 rep × (4 hiệp × 30s + 3 nghỉ hiệp × 15s) + 2 nghỉ rep × 60s
  //   = 10 + 3×165 + 120 = 625s
  const s = buildSchedule({ reps: 3, sets: 4, work: 30, restSet: 15, restRep: 60, prep: 10 });
  assert.equal(s.totalMs, 625_000);
});

test('buildSchedule đánh số rep/hiệp đúng', () => {
  const s = buildSchedule({ reps: 2, sets: 3, work: 10, restSet: 5, restRep: 20, prep: 0 });
  const work = s.phases.filter((p) => p.type === PHASE.WORK);
  assert.deepEqual(
    work.map((p) => `${p.rep}-${p.set}`),
    ['1-1', '1-2', '1-3', '2-1', '2-2', '2-3']
  );
});

test('buildSchedule chuẩn hoá cài đặt rác trước khi dựng', () => {
  const s = buildSchedule({ reps: -1, sets: 0, work: 0 });
  assert.equal(s.cfg.reps, LIMITS.reps.min);
  assert.equal(s.cfg.sets, LIMITS.sets.min);
  assert.equal(s.cfg.work, LIMITS.work.min);
  assert.ok(s.totalMs > 0);
});

test('phaseIndexAt tìm đúng pha, kể cả ngay tại mốc giao nhau', () => {
  const s = buildSchedule({ reps: 1, sets: 3, work: 10, restSet: 5, restRep: 0, prep: 4 });
  // prep 0–4s | work 4–14 | rest 14–19 | work 19–29 | rest 29–34 | work 34–44
  assert.equal(phaseIndexAt(s, 0), 0);
  assert.equal(phaseIndexAt(s, 3_999), 0);
  assert.equal(phaseIndexAt(s, 4_000), 1, 'mốc giao thuộc về pha SAU');
  assert.equal(phaseIndexAt(s, 13_999), 1);
  assert.equal(phaseIndexAt(s, 14_000), 2);
  assert.equal(phaseIndexAt(s, 34_000), 5);
});

test('phaseIndexAt kẹp biên hai đầu', () => {
  const s = buildSchedule({ reps: 1, sets: 1, work: 10, restSet: 0, restRep: 0, prep: 0 });
  assert.equal(phaseIndexAt(s, -1000), 0);
  assert.equal(phaseIndexAt(s, s.totalMs), 0);
  assert.equal(phaseIndexAt(s, s.totalMs + 999_999), 0);
});

test('phaseIndexAt trả -1 khi lịch rỗng', () => {
  assert.equal(phaseIndexAt({ phases: [], totalMs: 0 }, 0), -1);
});

test('phaseIndexAt khớp với tìm tuyến tính trên lịch lớn', () => {
  const s = buildSchedule({ reps: 20, sets: 8, work: 25, restSet: 12, restRep: 45, prep: 7 });
  const linear = (t) => s.phases.findIndex((p) => t < p.endMs);
  for (const t of [0, 1, 6_999, 7_000, 100_000, 500_123, s.totalMs - 1]) {
    assert.equal(phaseIndexAt(s, t), linear(t), `lệch tại t=${t}`);
  }
});

test('totalSets = số rep × số hiệp', () => {
  assert.equal(totalSets({ reps: 3, sets: 4 }), 12);
  assert.equal(totalSets({ reps: 1, sets: 1 }), 1);
});

test('describeStructure viết tiếng Việt và bỏ vế không liên quan', () => {
  const full = describeStructure({ reps: 3, sets: 4, work: 30, restSet: 15, restRep: 60 });
  assert.match(full, /4 hiệp × 30s/);
  assert.match(full, /nghỉ 15s giữa các hiệp/);
  assert.match(full, /nghỉ 60s rồi sang rep tiếp theo/);

  const single = describeStructure({ reps: 1, sets: 1, work: 30, restSet: 15, restRep: 60 });
  assert.doesNotMatch(single, /giữa các hiệp/);
  assert.doesNotMatch(single, /rep tiếp theo/);
});
