// @ts-check
/** Thanh ngang mô tả cả buổi tập, mỗi pha một khúc màu theo độ dài. */

import { themeOf } from '../theme.js';

/** Quá số này thì vẽ từng khúc là vô nghĩa (mỗi khúc mảnh hơn 1px) và rất chậm. */
const MAX_SEGMENTS = 160;

/**
 * Vẽ lại thanh timeline. Có chữ ký nội dung nên gọi lại với cùng lịch tập thì
 * không đụng vào DOM — hàm này bị gọi mỗi lần đổi cài đặt.
 * @param {HTMLElement} box  phần tử .tl chứa sẵn một .tl-in
 * @param {{type:string, durMs:number}[]} phases
 */
export function paintTimeline(box, phases) {
  const inner = box.querySelector('.tl-in');
  if (!inner) return;

  const signature = phases.length + ':' + phases.map((p) => p.durMs).join();
  if (box.dataset.signature === signature) return;
  box.dataset.signature = signature;

  inner.innerHTML = '';

  if (phases.length > MAX_SEGMENTS) {
    const solid = document.createElement('div');
    solid.style.cssText = `position:absolute;inset:0;background:${themeOf({ type: 'work' }).color};opacity:.85`;
    inner.appendChild(solid);
    return;
  }

  const frag = document.createDocumentFragment();
  phases.forEach((p, i) => {
    const seg = document.createElement('div');
    // flex-grow theo giây, không theo ms: số nhỏ hơn, kết quả y hệt.
    seg.style.cssText =
      `flex-grow:${p.durMs / 1000};flex-basis:0;background:${themeOf(p).color};` +
      (i < phases.length - 1 ? 'margin-right:1px;' : '');
    frag.appendChild(seg);
  });
  inner.appendChild(frag);
}
