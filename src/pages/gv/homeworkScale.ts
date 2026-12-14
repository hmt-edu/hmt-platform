// Thang điểm BTVN (R-GV-11, sửa 14/12/2026, mig 875): tối đa và bước lấy từ tham số Cài đặt homework_max_score, homework_score_step,
// không viết cứng ở giao diện. Điểm nhận xét tiêu chí (1–5) là thang khác, không dùng ở đây.

export const HOMEWORK_MAX_KEY = 'homework_max_score';
export const HOMEWORK_STEP_KEY = 'homework_score_step';

export type HomeworkScale = { max: number; step: number };

const ROUND_DIGITS = 4; // allow-number: làm tròn sai số số thực khi nhân bước (hiển thị)

/** Các mức điểm chọn được: từ một bước đến tối đa, cách nhau một bước (0,5 → 10 bước 0,5 là 20 mức). Thang hỏng thì không có mức nào. */
export function scoreOptions({ max, step }: HomeworkScale): number[] {
  if (!(max > 0) || !(step > 0) || step > max) return [];
  const count = Math.floor(max / step + 1e-9); // allow-number: dung sai số thực
  return Array.from({ length: count }, (_, i) => Number(((i + 1) * step).toFixed(ROUND_DIGITS)));
}

const NUMBER = new Intl.NumberFormat('vi-VN', { maximumFractionDigits: 1 }); // allow-number: một chữ số thập phân như máy chủ

/** «9,5»; chưa có điểm thì «—». */
export function formatScore(score: number | null): string {
  return score === null ? '—' : NUMBER.format(score);
}

/** «9,5/10»; chưa có điểm thì «—». */
export function scoreOutOf(score: number | null, max: number): string {
  return score === null ? '—' : `${NUMBER.format(score)}/${NUMBER.format(max)}`;
}

/** Chữ hướng dẫn thang: «0,5–10» (từ một bước đến tối đa). */
export function scaleRange({ max, step }: HomeworkScale): string {
  return `${NUMBER.format(step)}–${NUMBER.format(max)}`;
}

const TICK_PARTS = 5; // allow-number: số khoảng chia trục biểu đồ (hiển thị)

/** Mốc trục biểu đồ BTVN: từ 0 đến tối đa, chia đều («0, 2, 4, 6, 8, 10» khi tối đa 10). */
export function scaleTicks(max: number): { value: number; label: string }[] {
  return Array.from({ length: TICK_PARTS + 1 }, (_, i) => {
    const value = Number(((i * max) / TICK_PARTS).toFixed(ROUND_DIGITS));
    return { value, label: NUMBER.format(value) };
  });
}
