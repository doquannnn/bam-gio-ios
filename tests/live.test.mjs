import test from 'node:test';
import assert from 'node:assert/strict';

import {
  createLiveSurface,
  drawArtwork,
  defaultArtwork,
  APP_NAME,
  ACTIONS,
  POSITION_THROTTLE_MS,
} from '../src/js/live.js';
import { buildActivity, deadActivity } from '../src/js/activity.js';
import { createEngine } from '../src/js/engine.js';
import { fakeClock, fakeMedia, fakeCtx, runFor } from './helpers.mjs';

const CFG = { reps: 2, sets: 2, work: 10, restSet: 4, restRep: 8, prep: 5 };

/** Dựng engine + đồng hồ giả + surface đã bật sẵn. */
function boot(opts = {}) {
  const clock = fakeClock();
  const engine = createEngine({ now: clock.now });
  engine.load(CFG);
  const media = fakeMedia(opts.media);
  // Đồng hồ RIÊNG cho surface, để test tự quyết định lúc nào cái chặn tần suất
  // của setPositionState mở ra.
  let t = 0;
  const surface = createLiveSurface({
    win: media.win,
    nav: media.nav,
    now: () => t,
    makeArtwork: opts.makeArtwork || (() => 'data:image/png;base64,AA=='),
  });
  const push = () => {
    const snap = engine.snapshot();
    surface.update(buildActivity(snap), {
      elapsedMs: snap.elapsedMs,
      totalMs: snap.totalMs,
    });
  };
  return {
    clock,
    engine,
    media,
    surface,
    push,
    tick: (ms) => (t += ms),
    now: () => t,
  };
}

/* ------------------------- trình duyệt không hỗ trợ --------------------- */

test('không có Media Session thì mọi lời gọi đều im lặng, không ném', () => {
  const media = fakeMedia({ support: false });
  const s = createLiveSurface({ win: media.win, nav: media.nav });
  s.bind({ play() {} });
  s.enable();
  s.update(deadActivity(), { elapsedMs: 0, totalMs: 1000 });
  s.clear();
  s.disable();
  assert.equal(s.status().supported, false);
});

test('không có MediaMetadata thì bỏ qua phần chữ nhưng vẫn đặt được trạng thái', () => {
  const b = boot({ media: { hasMetadataCtor: false } });
  b.surface.enable();
  b.engine.start();
  b.push();
  assert.equal(b.media.log.metadata.length, 0);
  assert.deepEqual(b.media.log.playbackState, ['playing']);
});

test('không có setPositionState thì cũng không sao', () => {
  const b = boot({ media: { hasPositionState: false } });
  b.surface.enable();
  b.engine.start();
  b.push();
  assert.equal(b.media.log.metadata.length, 1);
});

/* --------------------------------- bật tắt ------------------------------ */

test('chưa bật công tắc thì không đụng gì vào màn hình khoá', () => {
  const b = boot();
  b.engine.start();
  b.push();
  assert.equal(b.media.log.metadata.length, 0);
  assert.equal(b.media.log.playbackState.length, 0);
  assert.equal(b.media.log.setHandlerCalls.length, 0);
});

test('bật lên là dựng thẻ và nhận đủ các hành động', () => {
  const b = boot();
  b.surface.enable();
  b.engine.start();
  b.push();
  assert.equal(b.media.log.metadata.length, 1);
  assert.deepEqual([...b.media.log.handlers.keys()].sort(), [...ACTIONS].sort());
  assert.equal(b.surface.status().bound, true);
});

test('tắt đi là gỡ sạch: xoá thẻ, trả lại nút cho app khác', () => {
  const b = boot();
  b.surface.enable();
  b.engine.start();
  b.push();
  b.surface.disable();

  assert.equal(b.media.ms.metadata, null);
  assert.equal(b.media.ms.playbackState, 'none');
  assert.equal(b.media.log.handlers.size, 0, 'phải gỡ hết handler');
  assert.equal(b.surface.status().bound, false);
});

test('buổi tập chưa bắt đầu thì thẻ tự dọn chứ không hiện thẻ rỗng', () => {
  const b = boot();
  b.surface.enable();
  b.engine.start();
  b.push();
  b.engine.reset();
  b.push();
  assert.equal(b.media.ms.metadata, null);
  assert.equal(b.media.ms.playbackState, 'none');
});

/* --------------------------------- nội dung ----------------------------- */

test('thẻ ghi tên pha, rep/hiệp và pha kế tiếp', () => {
  const b = boot();
  b.surface.enable();
  b.engine.start();
  runFor(b.engine, b.clock, 5500); // vào hiệp tập
  b.push();

  const meta = b.media.ms.metadata;
  assert.equal(meta.title, 'TẬP · Rep 1/2 · Hiệp 1/2');
  assert.equal(meta.artist, 'Tiếp theo: Nghỉ giữa hiệp');
  assert.equal(meta.album, APP_NAME);
});

test('tạm dừng hiện rõ ở cả chữ lẫn trạng thái phát', () => {
  const b = boot();
  b.surface.enable();
  b.engine.start();
  runFor(b.engine, b.clock, 1000);
  b.push();
  b.engine.pause();
  b.push();

  assert.match(b.media.ms.metadata.title, /\(tạm dừng\)/);
  assert.equal(b.media.ms.playbackState, 'paused');
});

test('xong buổi tập thì thẻ đổi sang lời tổng kết', () => {
  const b = boot();
  b.surface.enable();
  b.engine.start();
  runFor(b.engine, b.clock, 120_000);
  b.push();
  assert.equal(b.media.ms.metadata.title, 'Hoàn thành!');
  assert.match(b.media.ms.metadata.artist, /4 hiệp/);
  assert.equal(b.media.ms.playbackState, 'paused');
});

test('chữ chỉ dựng lại khi ĐỔI PHA, không phải mỗi giây', () => {
  // Nhét đồng hồ đếm ngược vào chữ là iOS cho chữ nhấp nháy và chạy chữ như
  // đổi bài hát. Phần nhúc nhích để cho thanh tiến độ lo.
  const b = boot();
  b.surface.enable();
  b.engine.start();
  b.push();
  assert.equal(b.media.log.metadata.length, 1);

  for (let i = 0; i < 4; i++) {
    runFor(b.engine, b.clock, 1000);
    b.push();
  }
  assert.equal(b.media.log.metadata.length, 1, 'vẫn trong pha chuẩn bị ⇒ không dựng lại');

  runFor(b.engine, b.clock, 2000); // sang pha tập
  b.push();
  assert.equal(b.media.log.metadata.length, 2);
});

/* ------------------------------ thanh tiến độ --------------------------- */

test('thanh tiến độ chạy theo cả buổi tập, không theo từng pha', () => {
  const b = boot();
  b.surface.enable();
  b.engine.start();
  runFor(b.engine, b.clock, 20_000);
  b.push();

  const last = b.media.log.position.at(-1);
  assert.equal(last.duration, 61); // 5 + 24 + 8 + 24
  assert.ok(Math.abs(last.position - 20) < 0.2, `position = ${last.position}`);
  assert.equal(last.playbackRate, 1);
});

test('vị trí bị chặn tần suất — vòng vẽ 10 lần/giây không đẩy 10 lần', () => {
  const b = boot();
  b.surface.enable();
  b.engine.start();
  for (let i = 0; i < 9; i++) {
    runFor(b.engine, b.clock, 100);
    b.tick(100);
    b.push();
  }
  assert.equal(b.media.log.position.length, 1, 'chưa qua ngưỡng thì chỉ đẩy lần đầu');

  b.tick(POSITION_THROTTLE_MS);
  b.push();
  assert.equal(b.media.log.position.length, 2);
});

test('lịch tập rỗng (duration 0) thì không gọi setPositionState', () => {
  // duration 0 là TypeError của spec. Kẹp biên ở đây chứ đừng để nó ném.
  const b = boot();
  b.surface.enable();
  b.surface.update(
    { ...deadActivity(), live: true },
    { elapsedMs: 0, totalMs: 0 }
  );
  assert.equal(b.media.log.position.length, 0);
});

test('elapsed lỡ vượt tổng thời gian thì kẹp lại chứ không ném', () => {
  const b = boot();
  b.surface.enable();
  b.surface.update({ ...deadActivity(), live: true }, { elapsedMs: 99_000, totalMs: 61_000 });
  const last = b.media.log.position.at(-1);
  assert.equal(last.duration, 61);
  assert.equal(last.position, 61);
});

test('số rác trong đồng hồ không làm vỡ gì', () => {
  const b = boot();
  b.surface.enable();
  b.surface.update({ ...deadActivity(), live: true }, { elapsedMs: NaN, totalMs: 61_000 });
  assert.equal(b.media.log.position.at(-1).position, 0);
  b.surface.update({ ...deadActivity(), live: true }, { elapsedMs: 0, totalMs: NaN });
  assert.equal(b.media.log.position.length, 1, 'totalMs rác ⇒ bỏ qua');
});

/* -------------------------------- hành động ----------------------------- */

test('bấm nút ở màn hình khoá thì gọi đúng hành động', () => {
  const b = boot();
  const calls = [];
  b.surface.bind({
    play: () => calls.push('play'),
    pause: () => calls.push('pause'),
    stop: () => calls.push('stop'),
    nexttrack: () => calls.push('skip'),
  });
  b.surface.enable();
  b.engine.start();
  b.push();

  for (const name of ACTIONS) b.media.fire(name);
  assert.deepEqual(calls, ['play', 'pause', 'stop', 'skip']);
});

test('hành động chưa được nối thì bấm cũng không ném', () => {
  const b = boot();
  b.surface.bind({});
  b.surface.enable();
  b.engine.start();
  b.push();
  assert.doesNotThrow(() => b.media.fire('play'));
});

test('trình duyệt từ chối một hành động thì mấy hành động kia vẫn sống', () => {
  const b = boot({ media: { throwOn: ['nexttrack'] } });
  const calls = [];
  b.surface.bind({ play: () => calls.push('play'), nexttrack: () => calls.push('skip') });
  b.surface.enable();
  b.engine.start();
  b.push();

  assert.equal(b.media.log.handlers.has('nexttrack'), false);
  b.media.fire('play');
  assert.deepEqual(calls, ['play']);
});

test('gắn handler đúng một lần dù update chạy liên tục', () => {
  const b = boot();
  b.surface.enable();
  b.engine.start();
  for (let i = 0; i < 5; i++) {
    runFor(b.engine, b.clock, 1000);
    b.push();
  }
  assert.equal(b.media.log.setHandlerCalls.length, ACTIONS.length);
});

/* --------------------------------- ảnh bìa ------------------------------ */

test('ảnh bìa chỉ vẽ lại khi đổi pha', () => {
  let drawn = 0;
  const b = boot({
    makeArtwork: () => {
      drawn += 1;
      return 'data:image/png;base64,AA==';
    },
  });
  b.surface.enable();
  b.engine.start();
  b.push();
  assert.equal(drawn, 1);

  runFor(b.engine, b.clock, 3000);
  b.push();
  assert.equal(drawn, 1, 'cùng pha ⇒ không vẽ lại');

  runFor(b.engine, b.clock, 3000); // sang pha tập
  b.push();
  assert.equal(drawn, 2);
});

test('vẽ ảnh bìa hỏng thì vẫn ra thẻ, chỉ là thiếu ảnh', () => {
  const b = boot({
    makeArtwork: () => {
      throw new Error('canvas chết');
    },
  });
  b.surface.enable();
  b.engine.start();
  b.push();
  assert.equal(b.media.ms.metadata.title.length > 0, true);
  assert.deepEqual(b.media.ms.metadata.artwork, []);
});

test('nội dung ảnh bìa: vệt màu của pha, tên pha, dòng rep/hiệp, tên app', () => {
  const clock = fakeClock();
  const engine = createEngine({ now: clock.now });
  engine.load(CFG);
  engine.start();
  runFor(engine, clock, 5500);
  const a = buildActivity(engine.snapshot());

  const ctx = fakeCtx();
  drawArtwork(ctx, a, 512);

  const rects = ctx.ops.filter((o) => o.op === 'fillRect');
  assert.equal(rects[0].fill, '#0A0C10', 'phải phủ nền trước');
  assert.equal(rects[1].fill, a.color, 'vệt màu phải mang màu của pha');

  const texts = ctx.ops.filter((o) => o.op === 'fillText').map((o) => o.text);
  assert.deepEqual(texts, ['TẬP', 'Rep 1/2 · Hiệp 1/2', APP_NAME]);
});

test('ảnh bìa không vẽ đồng hồ đếm ngược — ảnh chỉ đổi khi đổi pha', () => {
  // Vẽ số vào là số đứng yên và sai ngay giây sau đó.
  const clock = fakeClock();
  const engine = createEngine({ now: clock.now });
  engine.load(CFG);
  engine.start();
  const a = buildActivity(engine.snapshot());
  const ctx = fakeCtx();
  drawArtwork(ctx, a, 512);
  for (const o of ctx.ops.filter((x) => x.op === 'fillText')) {
    assert.doesNotMatch(o.text, /^\d+(:\d\d)?$/, `"${o.text}" trông như đồng hồ`);
  }
});

test('không có document thì ảnh bìa mặc định trả null chứ không ném', () => {
  assert.equal(defaultArtwork(null, deadActivity()), null);
  assert.equal(defaultArtwork({}, deadActivity()), null);
  assert.equal(defaultArtwork({ document: {} }, deadActivity()), null);
});

test('canvas không cho lấy context 2d thì cũng trả null', () => {
  const win = {
    document: { createElement: () => ({ getContext: () => null }) },
  };
  assert.equal(defaultArtwork(win, deadActivity()), null);
});

test('ảnh bìa mặc định dựng canvas đúng cỡ rồi xuất PNG', () => {
  const canvas = {
    width: 0,
    height: 0,
    getContext: () => fakeCtx(),
    toDataURL: (type) => `data:${type};base64,ZZ==`,
  };
  const win = { document: { createElement: () => canvas } };
  const url = defaultArtwork(win, deadActivity());
  assert.equal(url, 'data:image/png;base64,ZZ==');
  assert.equal(canvas.width, 512);
  assert.equal(canvas.height, 512);
});
