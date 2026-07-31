// @ts-check
/** Vài hàm DOM dùng chung. Cố tình mỏng — đây không phải framework. */

/**
 * @param {string} id
 * @returns {any}
 */
export const byId = (id) => document.getElementById(id);

/**
 * Tạo phần tử kèm thuộc tính và con.
 * @param {string} tag
 * @param {Record<string, any>} [props]  className/textContent/innerHTML/style/dataset/onclick…
 * @param {(Node|string)[]} [children]
 * @returns {any}
 */
export function el(tag, props = {}, children = []) {
  const node = document.createElement(tag);
  for (const [k, v] of Object.entries(props)) {
    if (v === undefined || v === null) continue;
    if (k === 'style' && typeof v === 'object') Object.assign(node.style, v);
    else if (k === 'dataset' && typeof v === 'object') Object.assign(node.dataset, v);
    else if (k in node) node[k] = v;
    else node.setAttribute(k, String(v));
  }
  for (const c of children) node.append(c);
  return node;
}

/**
 * Bật/tắt class `hidden`.
 * @param {Element} node
 * @param {boolean} visible
 */
export function show(node, visible) {
  node.classList.toggle('hidden', !visible);
}

/**
 * Gán textContent nhưng bỏ qua nếu không đổi — tránh làm VoiceOver đọc lại
 * và tránh layout thrash 10 lần/giây.
 * @param {any} node
 * @param {string} text
 */
export function setText(node, text) {
  if (node && node.textContent !== text) node.textContent = text;
}
