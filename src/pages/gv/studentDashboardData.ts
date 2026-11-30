// Kiểu dữ liệu app.teacher_student_dashboard (mig 756) phần giao diện đang dùng, và cách đặt chữ. Máy chủ tính mọi số.
import type { TagTone } from '../../ui/Data';
import { pointText } from './studentStatText';

export type DashboardMessage = {
  session_id: string;
  session_no: number | null;
  session_date: string;
  exported_at: string;
  exported_by_name: string | null;
  is_substitute: boolean;
  parent_message: string | null;
};

export type StudentDashboard = {
  attendance_counts: Record<string, { count: number; session_nos: number[] } | undefined>;
  absent_streak: { count: number; session_nos: number[] };
  review_change: { diff: number | null; window: number };
  sessions: { session_id: string }[];
  messages: DashboardMessage[];
};

/** "Buổi 3, 11"; không có buổi nào thì «—». */
export function numbersText(nos: number[]): string {
  return nos.length === 0 ? '—' : `Buổi ${nos.join(', ')}`;
}

/** Nhãn mức đổi điểm nhận xét so với các buổi trước; chưa đủ buổi (diff null) thì không có nhãn. */
export function reviewChangeTag(
  change: StudentDashboard['review_change'],
): { text: string; tone: TagTone } | null {
  const { diff } = change;
  if (diff === null) return null;
  if (diff === 0) return { text: 'Giữ nguyên', tone: 'neutral' };
  return diff > 0
    ? { text: `Tăng ${pointText(diff)}`, tone: 'success' }
    : { text: `Giảm ${pointText(-diff)}`, tone: 'warning' };
}

/** "Xuất bởi Tên" hoặc "Xuất bởi Tên (xuất thay)"; dòng cũ không lưu người xuất thì không ghi. */
export function exporterText(
  m: Pick<DashboardMessage, 'exported_by_name' | 'is_substitute'>,
): string | null {
  if (!m.exported_by_name) return null;
  return `Xuất bởi ${m.exported_by_name}${m.is_substitute ? ' (xuất thay)' : ''}`;
}
