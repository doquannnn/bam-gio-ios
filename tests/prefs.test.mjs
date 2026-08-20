import test from 'node:test';
import assert from 'node:assert/strict';

import { createPrefs, memoryStorage, STORAGE_KEY } from '../src/js/prefs.js';
import { DEFAULTS, LIMITS } from '../src/js/schedule.js';
import { fakeStorage, throwingStorage } from './helpers.mjs';

test('kho rỗng thì trả cài đặt mặc định', () => {
  const prefs = createPrefs(fakeStorage());
  const p = prefs.load();
  assert.deepEqual(p.settings, DEFAULTS);
  assert.equal(p.muted, false);
  assert.equal(p.keepAwake, true, 'giữ màn hình sáng phải BẬT sẵn');
  assert.equal(p.mixAudio, true, 'mở app không được cắt nhạc app khác');
  assert.equal(p.liveActivity, false, 'thẻ màn hình khoá phải TẮT sẵn');
});

test('JSON hỏng thì rơi về mặc định thay vì ném lỗi', () => {
  const prefs = createPrefs(fakeStorage({ [STORAGE_KEY]: '{ đây không phải json' }));
  assert.deepEqual(prefs.load().settings, DEFAULTS);
});

test('giá trị không phải object cũng không làm vỡ', () => {
  for (const junk of ['null', '42', '"chuỗi"', '[1,2,3]']) {
    const prefs = createPrefs(fakeStorage({ [STORAGE_KEY]: junk }));
    assert.deepEqual(prefs.load().settings, DEFAULTS, `vỡ với ${junk}`);
  }
});

test('giá trị ngoài biên bị kẹp lại khi đọc', () => {
  const prefs = createPrefs(
    fakeStorage({ [STORAGE_KEY]: JSON.stringify({ reps: 9999, work: 0, prep: -50 }) })
  );
  const s = prefs.load().settings;
  assert.equal(s.reps, LIMITS.reps.max);
  assert.equal(s.work, LIMITS.work.min);
  assert.equal(s.prep, LIMITS.prep.min);
});

test('thiếu khoá thì lấy mặc định cho riêng khoá đó', () => {
  const prefs = createPrefs(fakeStorage({ [STORAGE_KEY]: JSON.stringify({ reps: 7 }) }));
  const s = prefs.load().settings;
  assert.equal(s.reps, 7);
  assert.equal(s.sets, DEFAULTS.sets);
  assert.equal(s.work, DEFAULTS.work);
});

test('keepAwake chỉ tắt khi được ghi rõ là false', () => {
  const on = createPrefs(fakeStorage({ [STORAGE_KEY]: JSON.stringify({ keepAwake: true }) }));
  const off = createPrefs(fakeStorage({ [STORAGE_KEY]: JSON.stringify({ keepAwake: false }) }));
  const missing = createPrefs(fakeStorage({ [STORAGE_KEY]: JSON.stringify({}) }));
  assert.equal(on.load().keepAwake, true);
  assert.equal(off.load().keepAwake, false);
  assert.equal(missing.load().keepAwake, true);
});

test('mixAudio chỉ tắt khi được ghi rõ là false', () => {
  const on = createPrefs(fakeStorage({ [STORAGE_KEY]: JSON.stringify({ mixAudio: true }) }));
  const off = createPrefs(fakeStorage({ [STORAGE_KEY]: JSON.stringify({ mixAudio: false }) }));
  const missing = createPrefs(fakeStorage({ [STORAGE_KEY]: JSON.stringify({}) }));
  assert.equal(on.load().mixAudio, true);
  assert.equal(off.load().mixAudio, false);
  assert.equal(missing.load().mixAudio, true);
});

test('muted chỉ bật khi đúng bằng true', () => {
  const yes = createPrefs(fakeStorage({ [STORAGE_KEY]: JSON.stringify({ muted: true }) }));
  const weird = createPrefs(fakeStorage({ [STORAGE_KEY]: JSON.stringify({ muted: 'có' }) }));
  assert.equal(yes.load().muted, true);
  assert.equal(weird.load().muted, false);
});

test('liveActivity chỉ bật khi được ghi rõ là true', () => {
  // Ngược chiều mặc định với mixAudio/keepAwake: bật thẻ màn hình khoá là
  // giành chỗ Now Playing của app nhạc, không được tự tiện làm hộ người dùng.
  const on = createPrefs(fakeStorage({ [STORAGE_KEY]: JSON.stringify({ liveActivity: true }) }));
  const off = createPrefs(fakeStorage({ [STORAGE_KEY]: JSON.stringify({ liveActivity: false }) }));
  const missing = createPrefs(fakeStorage({ [STORAGE_KEY]: '{}' }));
  const junk = createPrefs(fakeStorage({ [STORAGE_KEY]: JSON.stringify({ liveActivity: 'có' }) }));

  assert.equal(on.load().liveActivity, true);
  assert.equal(off.load().liveActivity, false);
  assert.equal(missing.load().liveActivity, false);
  assert.equal(junk.load().liveActivity, false, 'giá trị lạ phải về false');
});

test('cài đặt cũ chưa từng biết tới liveActivity vẫn đọc được', () => {
  // Người đang dùng bản trước sẽ có sẵn một bản ghi thiếu khoá này.
  const prefs = createPrefs(
    fakeStorage({
      [STORAGE_KEY]: JSON.stringify({ reps: 4, muted: true, keepAwake: false, mixAudio: false }),
    })
  );
  const p = prefs.load();
  assert.equal(p.settings.reps, 4);
  assert.equal(p.muted, true);
  assert.equal(p.keepAwake, false);
  assert.equal(p.mixAudio, false);
  assert.equal(p.liveActivity, false);
});

test('ghi rồi đọc lại ra đúng những gì đã ghi', () => {
  const store = fakeStorage();
  const prefs = createPrefs(store);
  const written = {
    settings: { ...DEFAULTS, reps: 5, work: 45 },
    muted: true,
    keepAwake: false,
    mixAudio: false,
    liveActivity: true,
  };
  assert.equal(prefs.save(written), true);
  const read = prefs.load();
  assert.equal(read.settings.reps, 5);
  assert.equal(read.settings.work, 45);
  assert.equal(read.muted, true);
  assert.equal(read.keepAwake, false);
  assert.equal(read.mixAudio, false);
  assert.equal(read.liveActivity, true);
});

test('ghi cũng kẹp giá trị, không cho rác xuống đĩa', () => {
  const store = fakeStorage();
  const prefs = createPrefs(store);
  prefs.save({ settings: { ...DEFAULTS, reps: 10_000 }, muted: false, keepAwake: true });
  assert.equal(JSON.parse(store.dump()[STORAGE_KEY]).reps, LIMITS.reps.max);
});

test('KHÔNG bao giờ ghi state đang chạy xuống đĩa', () => {
  const store = fakeStorage();
  const prefs = createPrefs(store);
  prefs.save({ settings: DEFAULTS, muted: false, keepAwake: true });
  const saved = JSON.parse(store.dump()[STORAGE_KEY]);
  for (const forbidden of ['elapsedMs', 'startTs', 'baseMs', 'status', 'phaseIndex']) {
    assert.ok(!(forbidden in saved), `không được lưu "${forbidden}"`);
  }
});

test('storage bị chặn thì load trả mặc định, save trả false, không ném lỗi', () => {
  const prefs = createPrefs(throwingStorage());
  assert.deepEqual(prefs.load().settings, DEFAULTS);
  assert.equal(prefs.save({ settings: DEFAULTS, muted: false, keepAwake: true }), false);
});

test('memoryStorage dùng được thay cho localStorage', () => {
  const prefs = createPrefs(memoryStorage());
  prefs.save({ settings: { ...DEFAULTS, sets: 9 }, muted: false, keepAwake: true });
  assert.equal(prefs.load().settings.sets, 9);
});

test('createPrefs không có tham số vẫn chạy được', () => {
  const prefs = createPrefs();
  assert.deepEqual(prefs.load().settings, DEFAULTS);
  assert.equal(prefs.save({ settings: DEFAULTS, muted: false, keepAwake: true }), true);
});
