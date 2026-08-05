import test from 'node:test';
import assert from 'node:assert/strict';

import { createAudio, SESSION_MIX, SESSION_SOLO } from '../src/js/audio.js';
import { PHASE } from '../src/js/schedule.js';

/** Mọi loại session mà WebKit hiện nay biết. */
const ALL_TYPES = ['auto', 'playback', 'transient', 'transient-solo', 'ambient', 'play-and-record'];

/** Web Audio giả — ghi lại mọi nốt được tạo. */
function fakeWindow({
  hasAudio = true,
  hasAudioSession = true,
  state = 'running',
  sessionTypes = ALL_TYPES,
} = {}) {
  const notes = [];
  let resumed = 0;
  const navigator = {};
  if (hasAudioSession) {
    // Bắt chước thuộc tính kiểu enum của WebIDL: gán giá trị lạ thì bị bỏ qua
    // im lặng, KHÔNG ném lỗi. Đây là hành vi mà nhánh lùi trong audio.js dựa vào.
    let type = 'auto';
    navigator.audioSession = {
      get type() {
        return type;
      },
      set type(v) {
        if (sessionTypes.includes(v)) type = v;
      },
    };
  }

  class FakeAudioContext {
    constructor() {
      this.currentTime = 0;
      this.state = state;
      this.destination = { name: 'destination' };
    }
    resume() {
      resumed += 1;
      this.state = 'running';
    }
    createOscillator() {
      const note = { freq: null, type: null, started: null, stopped: null };
      notes.push(note);
      return {
        set type(v) {
          note.type = v;
        },
        frequency: { setValueAtTime: (f) => (note.freq = f) },
        connect() {},
        start: (t) => (note.started = t),
        stop: (t) => (note.stopped = t),
      };
    }
    createGain() {
      return {
        gain: { setValueAtTime() {}, exponentialRampToValueAtTime() {} },
        connect() {},
      };
    }
  }

  const win = { navigator, notes, resumeCount: () => resumed };
  if (hasAudio) win.AudioContext = FakeAudioContext;
  return win;
}

test('không trộn tiếng: unlock tạo AudioContext và đặt session = playback', () => {
  // Không có dòng audioSession thì iPhone gạt Silent là mất hết tiếng bíp.
  const win = fakeWindow();
  const audio = createAudio({ isMuted: () => false, win });
  assert.ok(audio.unlock());
  assert.equal(win.navigator.audioSession.type, SESSION_SOLO);
});

test('trộn tiếng: đặt session = transient để nhạc app khác chạy tiếp', () => {
  // 'playback' là loại độc chiếm — iOS dừng thẳng nhạc YouTube / Apple Music.
  const win = fakeWindow();
  const audio = createAudio({ isMuted: () => false, mixWithOthers: () => true, win });
  audio.unlock();
  assert.equal(win.navigator.audioSession.type, SESSION_MIX);
});

test('trình duyệt chưa biết transient thì lùi về ambient, không rơi về playback', () => {
  // Lùi về 'playback' là cắt nhạc người ta đang nghe — đúng cái vừa xin đừng làm.
  const win = fakeWindow({ sessionTypes: ['auto', 'playback', 'ambient'] });
  const audio = createAudio({ isMuted: () => false, mixWithOthers: () => true, win });
  assert.equal(audio.applySession(), 'ambient');
});

test('lật công tắc giữa buổi tập là đổi session ngay', () => {
  const win = fakeWindow();
  let mix = false;
  const audio = createAudio({ isMuted: () => false, mixWithOthers: () => mix, win });
  audio.unlock();
  assert.equal(win.navigator.audioSession.type, SESSION_SOLO);
  mix = true;
  audio.applySession();
  assert.equal(win.navigator.audioSession.type, SESSION_MIX);
  mix = false;
  audio.applySession();
  assert.equal(win.navigator.audioSession.type, SESSION_SOLO);
});

test('applySession không cần Web Audio — đặt được trước cả cú chạm đầu tiên', () => {
  // Gọi lúc mở app: chưa có cử chỉ chạm nên chưa tạo được AudioContext, nhưng
  // category thì vẫn phải đặt kịp trước khi có tiếng nào phát ra.
  const win = fakeWindow({ hasAudio: false });
  const audio = createAudio({ isMuted: () => false, mixWithOthers: () => true, win });
  assert.equal(audio.applySession(), SESSION_MIX);
  assert.equal(audio.unlock(), null);
});

test('không có audioSession thì applySession trả null, không ném lỗi', () => {
  const win = fakeWindow({ hasAudioSession: false });
  const audio = createAudio({ isMuted: () => false, mixWithOthers: () => true, win });
  assert.equal(audio.applySession(), null);
  assert.equal(createAudio({ isMuted: () => false, win: null }).applySession(), null);
});

test('unlock đánh thức context đang ngủ', () => {
  const win = fakeWindow({ state: 'suspended' });
  const audio = createAudio({ isMuted: () => false, win });
  audio.unlock();
  assert.equal(win.resumeCount(), 1);
});

test('unlock dùng lại đúng một context', () => {
  const win = fakeWindow();
  const audio = createAudio({ isMuted: () => false, win });
  assert.equal(audio.unlock(), audio.unlock());
});

test('trình duyệt không có audioSession vẫn chạy bình thường', () => {
  const win = fakeWindow({ hasAudioSession: false });
  const audio = createAudio({ isMuted: () => false, win });
  assert.ok(audio.unlock());
});

test('không có Web Audio thì trả null, không ném lỗi', () => {
  const win = fakeWindow({ hasAudio: false });
  const audio = createAudio({ isMuted: () => false, win });
  assert.equal(audio.unlock(), null);
  audio.countdown();
  audio.phaseChange(PHASE.WORK);
  audio.finished();
});

test('không có window (chạy trong Node) cũng không vỡ', () => {
  const audio = createAudio({ isMuted: () => false, win: null });
  assert.equal(audio.unlock(), null);
  audio.finished();
});

test('đang tắt tiếng thì không phát nốt nào', () => {
  const win = fakeWindow();
  const audio = createAudio({ isMuted: () => true, win });
  audio.countdown();
  audio.phaseChange(PHASE.WORK);
  audio.finished();
  assert.equal(win.notes.length, 0);
});

test('bật tiếng lại thì phát bình thường', () => {
  const win = fakeWindow();
  let muted = true;
  const audio = createAudio({ isMuted: () => muted, win });
  audio.countdown();
  assert.equal(win.notes.length, 0);
  muted = false;
  audio.countdown();
  assert.equal(win.notes.length, 1);
});

test('bíp đếm ngược là một nốt sóng vuông ngắn', () => {
  const win = fakeWindow();
  createAudio({ isMuted: () => false, win }).countdown();
  assert.equal(win.notes.length, 1);
  assert.equal(win.notes[0].type, 'square');
  assert.equal(win.notes[0].freq, 880);
});

test('vào hiệp tập kêu hai nốt cao, nghe rõ giữa phòng gym', () => {
  const win = fakeWindow();
  createAudio({ isMuted: () => false, win }).phaseChange(PHASE.WORK);
  assert.equal(win.notes.length, 2);
  assert.ok(win.notes.every((n) => n.freq >= 1000));
});

test('vào pha nghỉ kêu một nốt trầm, khác hẳn tiếng vào hiệp', () => {
  const win = fakeWindow();
  const audio = createAudio({ isMuted: () => false, win });
  audio.phaseChange(PHASE.REST_SET);
  assert.equal(win.notes.length, 1);
  assert.ok(win.notes[0].freq < 1000);
});

test('mỗi loại pha có tiếng riêng, không trùng nhau', () => {
  const signature = (type) => {
    const win = fakeWindow();
    createAudio({ isMuted: () => false, win }).phaseChange(type);
    return win.notes.map((n) => n.freq).join(',');
  };
  const sigs = [PHASE.WORK, PHASE.PREP, PHASE.REST_SET].map(signature);
  assert.equal(new Set(sigs).size, 3);
});

test('nhạc kết thúc là ba nốt đi lên', () => {
  const win = fakeWindow();
  createAudio({ isMuted: () => false, win }).finished();
  assert.equal(win.notes.length, 3);
  const freqs = win.notes.map((n) => n.freq);
  assert.deepEqual(freqs, [...freqs].sort((a, b) => a - b));
});

test('các nốt hoãn được xếp lịch nối tiếp, không chồng lên nhau', () => {
  const win = fakeWindow();
  createAudio({ isMuted: () => false, win }).finished();
  const starts = win.notes.map((n) => n.started);
  assert.deepEqual(starts, [...starts].sort((a, b) => a - b));
  assert.ok(starts[0] < starts[1] && starts[1] < starts[2]);
});
