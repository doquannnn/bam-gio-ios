// @ts-check
/**
 * Nhấn giữ nút +/− để tăng/giảm liên tục: chờ một nhịp đầu rồi tăng tốc dần
 * tới mức nhanh nhất.
 *
 * Tách khỏi DOM để test được — bộ hẹn giờ tiêm vào, còn phần gắn sự kiện
 * chuột/cảm ứng nằm ở views/settings-view.js.
 *
 * RÀNG BUỘC CHÍNH: CHỈ NHẬN MỘT NGÓN MỘT LÚC.
 * Bản trước giữ đúng một biến timer cho mỗi nút và không hề kiểm tra xem nút đã
 * bị giữ hay chưa. Chạm thêm ngón thứ hai (multi-touch, hay cạnh ngón cái quệt
 * vào) là ghi đè handle: chuỗi hẹn giờ cũ thành mồ côi, không ai clear nổi nữa
 * và chạy MÃI MÃI ở nhịp nhanh nhất — nhả cả hai tay rồi con số vẫn tự phi lên
 * tới biên, chỉ tải lại trang mới dứt. Đã đo được trên máy thật.
 */

/** Chờ bao lâu trước lần lặp đầu tiên. */
export const HOLD_FIRST_MS = 430;
/** Nhịp nhanh nhất khi đã tăng tốc hết cỡ. */
export const HOLD_FASTEST_MS = 55;
/** Mỗi lần lặp thì nhịp co lại còn bấy nhiêu phần. */
export const HOLD_ACCEL = 0.88;

/**
 * @param {object} deps
 * @param {() => void} deps.step                    một bước tăng/giảm
 * @param {(fn: Function, ms: number) => any} [deps.setTimeoutFn]
 * @param {(id: any) => void} [deps.clearTimeoutFn]
 */
export function createHoldRepeater(deps) {
  const step = deps.step;
  const setTimeoutFn = deps.setTimeoutFn || ((fn, ms) => setTimeout(fn, ms));
  const clearTimeoutFn = deps.clearTimeoutFn || ((id) => clearTimeout(id));

  /** @type {any} */
  let timer = null;
  /** pointerId của ngón đang giữ; null nghĩa là nút đang rảnh. */
  let heldBy = null;

  function schedule(delay) {
    timer = setTimeoutFn(() => {
      step();
      schedule(Math.max(HOLD_FASTEST_MS, delay * HOLD_ACCEL));
    }, delay);
  }

  /**
   * Bắt đầu giữ. Trả false nếu nút đã bị một ngón khác giữ rồi — lúc đó KHÔNG
   * bước và cũng không hẹn giờ, để không bao giờ tồn tại hai chuỗi cùng lúc.
   * @param {any} pointerId
   * @returns {boolean}
   */
  function press(pointerId) {
    if (heldBy !== null) return false;
    heldBy = pointerId;
    step();
    schedule(HOLD_FIRST_MS);
    return true;
  }

  /**
   * Nhả tay. Sự kiện của ngón khác không được phép cắt ngang ngón đang giữ.
   * @param {any} pointerId
   */
  function release(pointerId) {
    if (heldBy === null || pointerId !== heldBy) return;
    stop();
  }

  /** Dừng vô điều kiện. */
  function stop() {
    heldBy = null;
    if (timer !== null) {
      clearTimeoutFn(timer);
      timer = null;
    }
  }

  return { press, release, stop, isHeld: () => heldBy !== null };
}
