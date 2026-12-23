import { formatNumber } from '../../lib/format';

const MINUTES_PER_HOUR = 60; // allow-number: đổi đơn vị để hiển thị, không phải số nghiệp vụ
const HALF_HOUR = MINUTES_PER_HOUR / 2; // allow-number: nửa giờ, giờ tròn nửa không cần chú thích

/** Một chữ số lẻ, bỏ số 0 thừa (UX-C05): cả cột cùng một kiểu, «1,7» cạnh «25,5». */
const ONE_DECIMAL = new Intl.NumberFormat('vi-VN', { maximumFractionDigits: 1 });

/**
 * Soi UX Đào tạo (dòng 41, HMT-14): giờ học viết số kèm chữ «giờ», một kiểu số lẻ trong cột: «1,7 giờ», «25,5 giờ».
 * Số đầy đủ máy chủ trả vẫn xem được: giờ không tròn nửa giờ thì rê chuột thấy «1,66 giờ = 100 phút».
 */
export function hourText(n: number): string {
  return `${ONE_DECIMAL.format(n)} giờ`;
}

export function hourMinutesTitle(n: number): string | undefined {
  const minutes = Math.round(n * MINUTES_PER_HOUR);
  if (minutes % HALF_HOUR === 0) return undefined;
  return `${formatNumber(n)} giờ = ${formatNumber(minutes)} phút`;
}
