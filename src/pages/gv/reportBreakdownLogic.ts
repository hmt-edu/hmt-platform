// GV16 Giờ dạy: kiểu và phần tính hiển thị của app.teacher_report_hours_breakdown (migration 876). Máy chủ tính mọi số giờ;
// ở đây chỉ đổi sang tỷ lệ phần trăm để vẽ. Trường «rate» (thù lao) máy chủ có trả nhưng KHÔNG hiện cho giáo viên.
export type HoursBreakdown = {
  total_hours: number;
  sessions: number;
  by_session_group: { group_code: string; group_name: string; sessions: number; hours: number }[];
  by_class_kind: { kind_code: string; kind_name: string; sessions: number; hours: number }[];
  by_class: { class_id: string; kind_code: string; sessions: number; hours: number }[];
};

/** Chỉ nhận câu trả lời đủ khoá; thiếu thì coi như chưa có khối theo loại. */
export function asBreakdown(value: unknown): HoursBreakdown | undefined {
  const v = value as Partial<HoursBreakdown> | null | undefined;
  return v &&
    typeof v.total_hours === 'number' &&
    Array.isArray(v.by_session_group) &&
    Array.isArray(v.by_class_kind) &&
    Array.isArray(v.by_class)
    ? (v as HoursBreakdown)
    : undefined;
}

/** Phần trăm làm tròn số nguyên của part trên total; tổng 0 thì null (hiện «—»). */
export function sharePct(part: number, total: number): number | null {
  return total > 0 ? Math.round((part / total) * 100) : null; // allow-number: đổi tỉ lệ sang phần trăm
}
