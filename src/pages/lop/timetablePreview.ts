// LOP-05 xem trước đổi Time Table (mig 1041): kiểu dữ liệu và chữ tóm tắt (hàm thuần).
import { formatDate } from '../../lib/format';
import { WEEKDAY_LABEL } from './classLabels';

export type TimetablePreviewSession = {
  session_no?: number | null;
  session_date: string;
  start_time: string;
  end_time: string;
  teacher_name: string | null;
};

export type TimetablePreview = {
  apply_from: string;
  replaced: number;
  created: number;
  before: TimetablePreviewSession[];
  after: TimetablePreviewSession[];
};

/** «Thứ 4 06/01/2027»: thứ theo lịch của ngày học (yyyy-mm-dd). */
export function dayText(date: string): string {
  const d = new Date(`${date}T00:00:00Z`);
  const isoDow = ((d.getUTCDay() + 6) % 7) + 1; // allow-number: đổi getUTCDay (CN = 0) sang thứ ISO (Thứ 2 = 1 … CN = 7)
  return `${WEEKDAY_LABEL[isoDow] ?? ''} ${formatDate(date)}`.trim();
}

export function previewSummary(p: TimetablePreview): string {
  return `Từ ${dayText(p.apply_from)}: thay ${p.replaced} buổi chưa diễn ra, sinh ${p.created} buổi theo Time Table mới. Buổi trước ngày này giữ nguyên.`;
}
