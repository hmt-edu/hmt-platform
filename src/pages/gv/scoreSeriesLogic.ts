// GV11 «Điểm BTVN & kiểm tra»: dữ liệu hàm app.teacher_class_score_series (mig 830). Điểm do máy chủ tính; ở đây chỉ đổi điểm về cùng
// thang 10 của khung để VẼ (tooltip và bảng số giữ nguyên số gốc và thang gốc của từng loại).

export type ScoreSeriesRow = {
  session_id: string;
  session_no: number | null;
  session_date: string;
  type_code: string | null;
  homework_avg: number | null;
  test_avg: number | null;
  test_max: number | null;
};
export type ScoreSeries = {
  scale: { review_max: number; homework_max: number };
  rows: ScoreSeriesRow[];
};

/** Thang vẽ của khung GV11 («thang 10»). */
export const CHART_SCALE = 10; // allow-number: thang vẽ của khung GV11

/** Chỉ giữ buổi có BTVN hoặc kiểm tra (buổi trống không chiếm chỗ trên trục). */
export function scoredSessions(rows: ScoreSeriesRow[]): ScoreSeriesRow[] {
  return rows.filter((r) => r.homework_avg !== null || r.test_avg !== null);
}

/** Đổi điểm về thang vẽ; thiếu điểm hoặc thang không hợp lệ thì null. */
export function toChartScale(value: number | null, max: number | null): number | null {
  if (value === null || max === null || max <= 0) return null;
  return (value / max) * CHART_SCALE;
}
