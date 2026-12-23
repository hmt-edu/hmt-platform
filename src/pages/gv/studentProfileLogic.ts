// GV-13 Học sinh (hồ sơ rút gọn cho giáo viên): kiểu dữ liệu và hàm thuần. Máy chủ (app.teacher_student_profile) quyết quyền và tính mọi số (R-GV-13);
// trang chỉ đặt chữ. Không có số điện thoại, học phí, thông tin phụ huynh.

export type ProfileCriterion = { name: string; state: string | null; score: number | null };
export type ProfileSession = {
  session_id: string;
  session_no: number | null;
  session_date: string;
  status_code: string;
  attendance_code: string | null;
  attendance_name: string | null;
  criteria: ProfileCriterion[];
  /** Chỉ có khi em đã được xuất phiếu (R-GV-22). */
  exported_at?: string | null;
  parent_message?: string | null;
  homework: { status_code: string; status_name: string | null; score: number | null } | null;
};
export type StudentProfile = {
  student: { id: string; code: string; full_name: string };
  class: { id: string; code: string; subject_name: string | null };
  branch_name: string | null;
  summary: { marked: number; present: number; avg_score: number | null };
  sessions: ProfileSession[];
};

/** "Buổi 5 · 24/10" */
export function sessionLabel(s: Pick<ProfileSession, 'session_no' | 'session_date'>): string {
  const d = `${s.session_date.slice(8, 10)}/${s.session_date.slice(5, 7)}`; // allow-number: cắt chuỗi yyyy-mm-dd
  return `${s.session_no === null ? 'Buổi' : `Buổi ${s.session_no}`} · ${d}`;
}
