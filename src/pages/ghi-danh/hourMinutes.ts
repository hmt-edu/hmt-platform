import { formatNumber } from '../../lib/format';

const MINUTES_PER_HOUR = 60; // allow-number: đổi đơn vị để hiển thị, không phải số nghiệp vụ
const HALF_HOUR = MINUTES_PER_HOUR / 2; // allow-number: nửa giờ, giờ tròn nửa không cần chú thích

/**
 * Soi UX Đào tạo (dòng 41, HMT-14): giờ lẻ như 1,66 giờ khó đọc. Ô vẫn giữ số giờ máy chủ trả. Giờ không tròn
 * nửa giờ thì rê chuột thấy số phút («1,66 giờ = 100 phút»); giờ tròn hoặc nửa giờ thì không cần.
 */
export function hourMinutesTitle(n: number): string | undefined {
  const minutes = Math.round(n * MINUTES_PER_HOUR);
  if (minutes % HALF_HOUR === 0) return undefined;
  return `${formatNumber(n)} giờ = ${formatNumber(minutes)} phút`;
}
