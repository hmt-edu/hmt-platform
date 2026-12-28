import { formatNumber } from '../../lib/format';

const MINUTES_PER_HOUR = 60; // allow-number: đổi đơn vị để hiển thị, không phải số nghiệp vụ
const HALF_HOUR = MINUTES_PER_HOUR / 2; // allow-number: nửa giờ, giờ tròn nửa không cần chú thích

/**
 * Một hàm hiện giờ học cho mọi chỗ (Tester 12:05 28/12, thư Chat 12:20): số đúng như máy chủ trả (giờ numeric(6,2), tối đa
 * hai chữ số lẻ, bỏ số 0 thừa) kèm chữ «giờ», cùng cách hồ sơ ghi danh: «9,09 giờ», «25,5 giờ», «20 giờ». Trước đây danh sách
 * làm tròn một chữ số («9,1») nên lệch hồ sơ. Giờ không tròn nửa giờ thì rê chuột thấy thêm số phút.
 */
export function hourText(n: number): string {
  return `${formatNumber(n)} giờ`;
}

export function hourMinutesTitle(n: number): string | undefined {
  const minutes = Math.round(n * MINUTES_PER_HOUR);
  if (minutes % HALF_HOUR === 0) return undefined;
  return `${formatNumber(n)} giờ = ${formatNumber(minutes)} phút`;
}
