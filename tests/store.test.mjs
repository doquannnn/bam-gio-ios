import test from 'node:test';
import assert from 'node:assert/strict';

import { createStore } from '../src/js/store.js';
import { createPrefs, STORAGE_KEY } from '../src/js/prefs.js';
import { DEFAULTS, LIMITS } from '../src/js/schedule.js';
import { fakeStorage } from './helpers.mjs';

function setup(initial = {}) {
  const storage = fakeStorage(initial);
  const store = createStore(createPrefs(storage));
  return { store, storage, saved: () => JSON.parse(storage.dump()[STORAGE_KEY] || '{}') };
}

test('khởi tạo từ cài đặt đã lưu', () => {
  const { store } = setup({ [STORAGE_KEY]: JSON.stringify({ reps: 6, muted: true }) });
  assert.equal(store.get().settings.reps, 6);
  assert.equal(store.get().muted, true);
});

test('setSetting đổi giá trị và ghi xuống đĩa ngay', () => {
  const { store, saved } = setup();
  store.setSetting('work', 42);
  assert.equal(store.get().settings.work, 42);
  assert.equal(saved().work, 42);
});

test('setSetting kẹp về biên hợp lệ', () => {
  const { store } = setup();
  store.setSetting('reps', 9999);
  assert.equal(store.get().settings.reps, LIMITS.reps.max);
  store.setSetting('restSet', -10);
  assert.equal(store.get().settings.restSet, LIMITS.restSet.min);
});

test('setSetting làm tròn số lẻ', () => {
  const { store } = setup();
  store.setSetting('work', 30.7);
  assert.equal(store.get().settings.work, 31);
});

test('setSetting bỏ qua khoá lạ', () => {
  const { store } = setup();
  const before = { ...store.get().settings };
  store.setSetting('khongCoThat', 5);
  assert.deepEqual(store.get().settings, before);
});

test('bumpSetting cộng/trừ theo bước', () => {
  const { store } = setup();
  const start = store.get().settings.work;
  store.bumpSetting('work', 5);
  assert.equal(store.get().settings.work, start + 5);
  store.bumpSetting('work', -5);
  assert.equal(store.get().settings.work, start);
});

test('bumpSetting không vượt biên khi nhấn giữ liên tục', () => {
  const { store } = setup();
  for (let i = 0; i < 500; i++) store.bumpSetting('prep', 5);
  assert.equal(store.get().settings.prep, LIMITS.prep.max);
  for (let i = 0; i < 500; i++) store.bumpSetting('prep', -5);
  assert.equal(store.get().settings.prep, LIMITS.prep.min);
});

test('người đăng ký được báo mỗi lần đổi', () => {
  const { store } = setup();
  let calls = 0;
  store.subscribe(() => (calls += 1));
  store.setSetting('work', 11);
  store.setMuted(true);
  store.setKeepAwake(false);
  assert.equal(calls, 3);
});

test('gán lại đúng giá trị cũ thì không báo, không ghi lại', () => {
  const { store } = setup();
  let calls = 0;
  store.subscribe(() => (calls += 1));
  store.setSetting('work', DEFAULTS.work);
  store.setMuted(false);
  store.setKeepAwake(true);
  assert.equal(calls, 0);
});

test('huỷ đăng ký thì thôi nhận báo', () => {
  const { store } = setup();
  let calls = 0;
  const off = store.subscribe(() => (calls += 1));
  store.setSetting('work', 11);
  off();
  store.setSetting('work', 12);
  assert.equal(calls, 1);
});

test('setMuted, setKeepAwake, setMixAudio và setLiveActivity được lưu lại', () => {
  const { store, saved } = setup();
  store.setMuted(true);
  store.setKeepAwake(false);
  store.setMixAudio(false);
  store.setLiveActivity(true);
  assert.equal(saved().muted, true);
  assert.equal(saved().keepAwake, false);
  assert.equal(saved().mixAudio, false);
  assert.equal(saved().liveActivity, true);
});

test('lật công tắc màn hình khoá thì báo cho người đăng ký', () => {
  const { store } = setup();
  let calls = 0;
  store.subscribe(() => (calls += 1));
  store.setLiveActivity(true);
  assert.equal(calls, 1);
  store.setLiveActivity(true);
  assert.equal(calls, 1, 'đặt lại đúng giá trị cũ thì không báo');
  store.setLiveActivity(false);
  assert.equal(calls, 2);
});

test('get() trả state mới sau mỗi lần đổi, không sửa tại chỗ', () => {
  const { store } = setup();
  const before = store.get();
  store.setSetting('work', 99);
  assert.notEqual(store.get(), before, 'phải là object mới');
  assert.equal(before.settings.work, DEFAULTS.work, 'ảnh chụp cũ không được đổi theo');
});
