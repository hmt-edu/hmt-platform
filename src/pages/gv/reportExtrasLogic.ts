// GV2-07 Báo cáo: kiểu và phần đặt chữ của các ô bổ sung (app.teacher_report_extras, migration 768). Máy chủ tính mọi số.
import { trendTag } from './classStudentsLogic';
import { hoursText } from './hoursLogic';

type Trend = 'TANG' | 'GIAM' | 'NGANG' | null;

export type ReportExtras = {
  hours_by_week: { week_start: string; sessions: number; hours: number }[];
  cancelled_by_class: { class_id: string; cancelled: number }[];
  stage_late_avg_hours: Record<'attendance' | 'review' | 'homework', number | null>;
  class_report: {
    send_due_hours: number;
    late_avg_hours: number | null;
    unexported: { session_id: string; send_due: string }[];
  };
  classes_overview: {
    classes: number;
    attendance_rate: number | null;
    homework_rate: number | null;
    review_avg: number | null;
  };
  class_trend: { class_id: string; trend: Trend; diff: number | null }[];
  top_improvers: {
    student_id: string;
    class_id: string;
    full_name: string;
    class_code: string;
    review_avg: number;
    diff: number;
  }[];
};

/** Chỉ nhận câu trả lời đủ khoá; thiếu thì coi như chưa có số bổ sung. */
export function asExtras(value: unknown): ReportExtras | undefined {
  const v = value as Partial<ReportExtras> | null | undefined;
  return v &&
    Array.isArray(v.hours_by_week) &&
    Array.isArray(v.cancelled_by_class) &&
    Array.isArray(v.class_trend) &&
    Array.isArray(v.top_improvers) &&
    Array.isArray(v.class_report?.unexported) &&
    v.stage_late_avg_hours &&
    v.classes_overview
    ? (v as ReportExtras)
    : undefined;
}

/** Số buổi huỷ của một lớp; lớp không có trong danh sách là không huỷ buổi nào. */
export function cancelledOf(extras: ReportExtras, classId: string): string {
  const n = extras.cancelled_by_class.find((c) => c.class_id === classId)?.cancelled;
  return n ? String(n) : '—';
}

export function lateAvgText(hours: number | null | undefined): string {
  return hours === null || hours === undefined ? '—' : hoursText(hours);
}

export function classTrendText(extras: ReportExtras, classId: string): string {
  const row = extras.class_trend.find((c) => c.class_id === classId);
  return (row && trendTag(row.trend, row.diff)?.label) || '—';
}

/** «27/11 07:30» theo giờ Việt Nam; buổi không có trong danh sách thì «—». */
export function sendDueText(extras: ReportExtras, sessionId: string): string {
  const at = extras.class_report.unexported.find((u) => u.session_id === sessionId)?.send_due;
  if (!at) return '—';
  const parts = new Intl.DateTimeFormat('vi-VN', {
    timeZone: 'Asia/Ho_Chi_Minh',
    day: '2-digit',
    month: '2-digit',
    hour: '2-digit',
    minute: '2-digit',
    hourCycle: 'h23',
  }).formatToParts(new Date(at));
  const get = (type: Intl.DateTimeFormatPartTypes) =>
    parts.find((p) => p.type === type)?.value ?? '';
  return `${get('day')}/${get('month')} ${get('hour')}:${get('minute')}`;
}
