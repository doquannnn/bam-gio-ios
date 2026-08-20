// @ts-check
/**
 * Icon vẽ tay bằng SVG inline — không tải font icon, không gọi CDN.
 * Mỗi hàm nhận kích thước (px) và trả chuỗi SVG.
 *
 * LƯU Ý CSS: những SVG này được nhét vào nhiều chỗ, trong đó có phần giữa vòng
 * tròn đếm giờ. Đừng viết selector kiểu `.ring-box svg` — nó sẽ tóm luôn icon
 * lồng bên trong và bóp méo chúng. Vòng tròn tiến độ có class riêng
 * `.ring-progress`, hãy nhắm đúng vào đó.
 */

/** @typedef {(size: number) => string} Icon */

const svg = (size, attrs, body) =>
  `<svg width="${size}" height="${size}" viewBox="0 0 24 24" ${attrs} aria-hidden="true" focusable="false">${body}</svg>`;

const filled = (size, body) => svg(size, 'fill="currentColor"', body);
const stroked = (size, body, w = 2) =>
  svg(
    size,
    `fill="none" stroke="currentColor" stroke-width="${w}" stroke-linecap="round" stroke-linejoin="round"`,
    body
  );

/** @type {Record<string, Icon>} */
export const ICON = {
  play: (s) =>
    filled(s, '<path d="M7 4.2v15.6c0 .8.9 1.3 1.6.9l12-7.8c.6-.4.6-1.3 0-1.7l-12-7.8C7.9 2.9 7 3.4 7 4.2z"/>'),

  pause: (s) =>
    filled(
      s,
      '<rect x="6" y="4" width="4.2" height="16" rx="1.4"/><rect x="13.8" y="4" width="4.2" height="16" rx="1.4"/>'
    ),

  reset: (s) => stroked(s, '<path d="M3.5 12a8.5 8.5 0 1 0 2.6-6.1L3 9"/><path d="M3 4v5h5"/>'),

  skip: (s) => stroked(s, '<path d="M5 5l9 7-9 7z" fill="currentColor"/><path d="M19 5v14"/>'),

  volume: (s) =>
    stroked(
      s,
      '<path d="M3 9.5h3.5L11.5 5v14L6.5 14.5H3z" fill="currentColor"/><path d="M16 9.2a4.2 4.2 0 0 1 0 5.6"/><path d="M18.7 6.6a8 8 0 0 1 0 10.8"/>'
    ),

  volumeOff: (s) =>
    stroked(
      s,
      '<path d="M3 9.5h3.5L11.5 5v14L6.5 14.5H3z" fill="currentColor"/><path d="M16.5 9.5l5 5"/><path d="M21.5 9.5l-5 5"/>'
    ),

  chevronLeft: (s) => stroked(s, '<path d="M15 5l-7 7 7 7"/>', 2.2),

  chevronDown: (s) => stroked(s, '<path d="M5 9l7 7 7-7"/>', 2.2),

  // Ô vuông bo góc — nút "kết thúc" của thẻ Live Activity.
  stop: (s) => filled(s, '<rect x="6" y="6" width="12" height="12" rx="2.6"/>'),

  // Mũi tên chếch lên phải: mở buổi tập đang chạy ra màn hình đếm giờ.
  openUp: (s) => stroked(s, '<path d="M8 16L16 8"/><path d="M9.5 8H16v6.5"/>', 2.1),

  minus: (s) => stroked(s, '<path d="M5 12h14"/>', 2.2),

  plus: (s) => stroked(s, '<path d="M5 12h14M12 5v14"/>', 2.2),

  bell: (s) =>
    filled(
      s,
      '<rect x="1.5" y="9" width="3.2" height="6" rx="1.4"/><rect x="19.3" y="9" width="3.2" height="6" rx="1.4"/>' +
        '<rect x="5" y="7.4" width="3.6" height="9.2" rx="1.5"/><rect x="15.4" y="7.4" width="3.6" height="9.2" rx="1.5"/>' +
        '<rect x="8" y="10.6" width="8" height="2.8" rx="1.2"/>'
    ),

  // Cúp: miệng cốc trên cùng, hai quai hai bên, chân và đế ở dưới — dựng đứng.
  trophy: (s) =>
    stroked(
      s,
      '<path d="M7.5 3.5h9v5.2a4.5 4.5 0 0 1-9 0z"/>' +
        '<path d="M7.5 5H4.8v1.6a3.2 3.2 0 0 0 3.2 3.2"/>' +
        '<path d="M16.5 5h2.7v1.6a3.2 3.2 0 0 1-3.2 3.2"/>' +
        '<path d="M12 13.2v3.1"/>' +
        '<path d="M8.6 20.5h6.8l-.9-4.2H9.5z"/>',
      1.9
    ),

  sun: (s) =>
    svg(
      s,
      'fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"',
      '<circle cx="12" cy="12" r="4" fill="currentColor" stroke="none"/>' +
        '<path d="M12 2v2M12 20v2M2 12h2M20 12h2M5 5l1.5 1.5M17.5 17.5L19 19M19 5l-1.5 1.5M6.5 17.5L5 19"/>'
    ),

  moon: (s) => stroked(s, '<path d="M20 14.5A8.5 8.5 0 0 1 9.5 4a8.5 8.5 0 1 0 10.5 10.5z"/>'),
};
