// GV2-05 Biểu đồ điểm nhận xét cả lớp: dữ liệu hàm app.teacher_class_review_trend (mig 745) và phép đặt điểm lên khung vẽ.
// Điểm từng nhóm của từng buổi do máy chủ tính (R-GV-02, R-GV-03); ở đây không tính lại, chỉ đổi điểm thành toạ độ.

export type ReviewGroup = 'THAI_DO' | 'TIEP_THU' | 'VAN_DUNG';

export type ReviewTrendRow = {
  session_id: string;
  session_no: number | null;
  session_date: string;
} & Record<ReviewGroup, number | null>;

/** Ba nhóm tiêu chí, màu và kiểu nét theo khung GV2-05 (nét khác nhau để không chỉ phân biệt bằng màu). */
export const REVIEW_GROUPS: { key: ReviewGroup; name: string; color: string; dash?: string }[] = [
  { key: 'THAI_DO', name: 'Thái độ', color: 'var(--info-solid)' },
  { key: 'TIEP_THU', name: 'Tiếp thu', color: 'var(--success-solid)', dash: '6 4' },
  { key: 'VAN_DUNG', name: 'Vận dụng', color: 'var(--warning-solid)', dash: '2 3' },
];

/** Chỉ giữ buổi có ít nhất một điểm (buổi chưa nhận xét không chiếm chỗ trên trục). */
export function scoredRows(rows: ReviewTrendRow[]): ReviewTrendRow[] {
  return rows.filter((r) => REVIEW_GROUPS.some((g) => r[g.key] !== null));
}

const STEP = 0.5; // allow-number: khoảng cách vạch trục điểm trên biểu đồ

/** Vạch trục đứng: bao trọn các điểm đang có, chừa một vạch phía dưới, tròn tới nửa điểm. Không giả định thang điểm. */
export function scoreTicks(rows: ReviewTrendRow[]): number[] {
  const values = rows.flatMap((r) => REVIEW_GROUPS.map((g) => r[g.key])).filter((v) => v !== null);
  if (values.length === 0) return [];
  const low = Math.max(0, Math.floor(Math.min(...values) / STEP) * STEP - STEP);
  const high = Math.max(Math.ceil(Math.max(...values) / STEP) * STEP, low + STEP);
  return Array.from({ length: Math.round((high - low) / STEP) + 1 }, (_, i) => low + i * STEP);
}

/** Dàn nhãn cuối đường cho khỏi đè nhau: giữ thứ tự trên dưới, mỗi nhãn cách nhau ít nhất `gap`. */
export function spreadLabels<T extends { y: number }>(labels: T[], gap: number): T[] {
  let last = -Infinity;
  return [...labels]
    .sort((a, b) => a.y - b.y)
    .map((l) => {
      last = Math.max(l.y, last + gap);
      return { ...l, y: last };
    });
}
