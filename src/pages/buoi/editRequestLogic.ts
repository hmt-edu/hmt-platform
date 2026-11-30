// Yêu cầu sửa sau Done trên trang Buổi học (C-30-15, R-GV-23, R-GIO-07): nhãn và nút được hiện theo loại, tình trạng, quyền.
// Luật do máy chủ quyết (app.decide_session_edit_request, app.correct_attendance_after_done); ở đây chỉ ẩn nút người xem không dùng được.
import type { SessionEditRequest } from './useSessionData';

/** Nhãn loại sửa (mã cố định trong bảng app.session_edit_request, mig 729). */
export const EDIT_TARGET_LABEL: Record<SessionEditRequest['target'], string> = {
  DIEM_DANH: 'Sửa điểm danh',
  NHAN_XET: 'Sửa nhận xét',
};

/** Nhãn tình trạng yêu cầu (mã cố định trong bảng app.session_edit_request, mig 729). */
export const EDIT_STATUS_LABEL: Record<SessionEditRequest['status_code'], string> = {
  CHO_DUYET: 'Chờ duyệt',
  DA_DUYET: 'Đã duyệt, chờ giáo viên sửa',
  TU_CHOI: 'Từ chối',
  DA_SUA: 'Đã sửa',
  DA_DONG: 'Đã đóng theo ticket',
};

export const EDIT_STATUS_TONE: Record<
  SessionEditRequest['status_code'],
  'neutral' | 'success' | 'warning' | 'danger' | 'info'
> = {
  CHO_DUYET: 'warning',
  DA_DUYET: 'info',
  TU_CHOI: 'danger',
  DA_SUA: 'success',
  DA_DONG: 'neutral',
};

export type EditPerms = {
  /** Điểm danh · Duyệt ở cơ sở của buổi (Quản lý cơ sở, Admin). */
  canApprove: boolean;
  /** Có quyền phân hệ Quản trị (chỉ Admin): dùng tạm cho duyệt nhận xét khi chưa có vai quản lý đào tạo. */
  isAdmin: boolean;
};

export type EditActions = { correct: boolean; approve: boolean; reject: boolean };

/**
 * Nút trên một yêu cầu đang Chờ duyệt.
 * - Điểm danh (anh chốt 30/11 10:48, R-GIO-07): Quản lý cơ sở hoặc Admin sửa thẳng (yêu cầu tự chuyển Đã sửa) hoặc từ chối; không có «Duyệt».
 * - Nhận xét (R-GV-23: quản lý đào tạo duyệt): danh mục vai chưa có quản lý đào tạo nên TẠM chỉ hiện cho Admin (C-30-15).
 */
export function editActions(r: SessionEditRequest, p: EditPerms): EditActions {
  const none = { correct: false, approve: false, reject: false };
  if (r.status_code !== 'CHO_DUYET' || !p.canApprove) return none;
  if (r.target === 'DIEM_DANH') return { correct: true, approve: false, reject: true };
  return p.isAdmin ? { correct: false, approve: true, reject: true } : none;
}

/** Số yêu cầu đang chờ duyệt, để hiện trên tên thẻ. */
export function pendingCount(rows: SessionEditRequest[]): number {
  return rows.filter((r) => r.status_code === 'CHO_DUYET').length;
}
