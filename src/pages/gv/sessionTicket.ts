// Hai hộp thoại của màn Buổi dạy (khung GV2-01_hop_thoai_ticket, _bao_van_hanh; migration 757). Luật: R-V2-21, R-GV-08.
// Nhóm con sửa, danh mục lý do, danh sách em đều do máy chủ trả; giao diện không viết cứng mã nhóm con.
import { formatDate } from '../../lib/format';
import type { SessionOverview } from './sessionContent';

export type EditTarget = 'NHAN_XET' | 'DIEM_DANH';

export type EditOptions = {
  categories: { code: string; name: string; edit_target: EditTarget }[];
  reasons: { code: string; name: string }[];
  students: { id: string; name: string; status_code: string | null; open_targets: EditTarget[] }[];
};

export type EditDraft = {
  categoryCode: string;
  studentId: string;
  reasonCode: string;
  description: string;
};

/** Ô «Lý do» bắt buộc ở giao diện (máy chủ chỉ kiểm khi có gửi). */
export function isEditDraftComplete(d: EditDraft): boolean {
  return (
    d.categoryCode !== '' &&
    d.studentId !== '' &&
    d.reasonCode !== '' &&
    d.description.trim() !== ''
  );
}

export function subjectLine(o: SessionOverview): string {
  const name = o.subject_name ?? o.class_code;
  return o.session_no ? `${name} · Buổi ${o.session_no}` : name;
}

/** «Thứ Hai 30/11/2026 · 19:45–21:15». */
export function whenLine(o: SessionOverview): string {
  const weekday = new Intl.DateTimeFormat('vi-VN', { weekday: 'long', timeZone: 'UTC' }).format(
    new Date(`${o.session_date}T00:00:00Z`),
  );
  return `${weekday} ${formatDate(o.session_date)} · ${o.start_time.slice(0, 5)}–${o.end_time.slice(0, 5)}`;
}

export function editTicketPayload(
  o: SessionOverview,
  classId: string,
  options: EditOptions,
  d: EditDraft,
): Record<string, string> {
  const category = options.categories.find((c) => c.code === d.categoryCode);
  return {
    category_code: d.categoryCode,
    class_id: classId,
    session_id: o.session_id,
    student_id: d.studentId,
    reason_code: d.reasonCode,
    title: `${category?.name ?? ''} · ${o.class_code} · Buổi ${o.session_no ?? ''}`.trim(),
    description: d.description.trim(),
  };
}

/** Buổi Nháp đã tới giờ học (giờ Việt Nam): danh sách chưa chốt, giáo viên báo vận hành được. */
export function needsOpsReport(o: SessionOverview, now: Date): boolean {
  return (
    o.status_code === 'NHAP' &&
    now.getTime() >= new Date(`${o.session_date}T${o.start_time.slice(0, 5)}:00+07:00`).getTime()
  );
}
