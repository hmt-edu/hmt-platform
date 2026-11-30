// GV2-07 Báo cáo, tab Lớp học: thẻ «Lớp cần chú ý» (app.teacher_report_content_attention, migration 769).
// Máy chủ chọn lớp và trả ngưỡng (tham số QT-09 teacher_class_attention_*); giao diện chỉ đặt chữ, không giữ số ngưỡng nào.
import { pctText } from './reportLogic';

export type AttentionReason = 'CHUYEN_CAN_THAP' | 'BTVN_THAP';

export type AttentionClass = {
  class_id: string;
  class_code: string;
  attendance_rate: number | null;
  homework_rate: number | null;
  reasons: AttentionReason[];
};

export type ClassAttention = {
  attendance_rate_min: number | null;
  homework_rate_min: number | null;
  classes: AttentionClass[];
};

/** Lấy phần `attention` của câu trả lời; thiếu khoá thì coi như lỗi dữ liệu (undefined). */
export function asClassAttention(value: unknown): ClassAttention | undefined {
  const a = (value as { attention?: Partial<ClassAttention> } | null | undefined)?.attention;
  return a && Array.isArray(a.classes) ? (a as ClassAttention) : undefined;
}

/** «làm BTVN 50,0%» hoặc «chuyên cần 65,5%, làm BTVN 50,0%»: chỉ nêu lý do máy chủ trả, tỉ lệ cùng định dạng bảng theo lớp. */
export function attentionReasonText(c: AttentionClass): string {
  const parts: string[] = [];
  if (c.reasons.includes('CHUYEN_CAN_THAP')) parts.push(`chuyên cần ${pctText(c.attendance_rate)}`);
  if (c.reasons.includes('BTVN_THAP')) parts.push(`làm BTVN ${pctText(c.homework_rate)}`);
  return parts.join(', ');
}

const THRESHOLD = new Intl.NumberFormat('vi-VN', { maximumFractionDigits: 1 }); // allow-number: số lẻ khi hiện

/** Ngưỡng in gọn: 70 → «70%», 72,5 → «72,5%»; chưa có thì «—». */
const thresholdText = (v: number | null) => (v === null ? '—' : `${THRESHOLD.format(v)}%`);

/** Câu giải thích ngưỡng, số lấy từ máy chủ. */
export function attentionRuleText(a: ClassAttention): string {
  return `Lớp có chuyên cần dưới ${thresholdText(a.attendance_rate_min)} hoặc làm BTVN dưới ${thresholdText(a.homework_rate_min)} trong tháng. Ngưỡng do Admin đặt.`;
}
