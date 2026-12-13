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
  { key: 'TIEP_THU', name: 'Kiến thức', color: 'var(--success-solid)', dash: '6 4' },
  { key: 'VAN_DUNG', name: 'Kỹ năng', color: 'var(--warning-solid)', dash: '2 3' },
];

/** Chỉ giữ buổi có ít nhất một điểm (buổi chưa nhận xét không chiếm chỗ trên trục). */
export function scoredRows(rows: ReviewTrendRow[]): ReviewTrendRow[] {
  return rows.filter((r) => REVIEW_GROUPS.some((g) => r[g.key] !== null));
}

/** Điểm trung bình từng nhóm trên các buổi đã có điểm (bỏ buổi chưa chấm nhóm đó); nhóm chưa có điểm nào thì null. */
export function groupAverages(rows: ReviewTrendRow[]): { key: ReviewGroup; avg: number | null }[] {
  return REVIEW_GROUPS.map((g) => {
    const values = rows.map((r) => r[g.key]).filter((v): v is number => v !== null);
    return {
      key: g.key,
      avg: values.length === 0 ? null : values.reduce((a, b) => a + b, 0) / values.length,
    };
  });
}

/** Đầu thang của thanh: tròn lên tới nửa điểm trên giá trị lớn nhất đang có (không giả định thang điểm của trung tâm). */
export function barTop(avgs: (number | null)[]): number {
  const values = avgs.filter((v): v is number => v !== null);
  return values.length === 0 ? 0 : Math.ceil(Math.max(...values) / STEP) * STEP;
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
