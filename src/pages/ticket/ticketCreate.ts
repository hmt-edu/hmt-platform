// Luật nhập biểu mẫu tạo ticket (CSN-03 Tạo mới): kiểm trước khi gọi app.create_ticket. Luật chặn thật nằm ở hàm DB (AS-02, AS-10).
import type { TicketCategory } from './useTicketData';

export type TicketDraft = {
  type: 'DN' | 'KN';
  title: string;
  channel: string;
  parentId: string;
  groupCode: string;
  categoryCode: string;
  description: string;
  studentId: string;
  priority: string;
  /** Ghi danh gắn ticket (CSN03 khối Liên kết); bắt buộc với nhóm con có nghiệp vụ trên ghi danh (soi UX CSKH 22/12, dòng 13). */
  enrollmentId?: string;
  /** Lớp hiện tại của ghi danh đã chọn (gửi kèm để ticket hiện Lớp). */
  classId?: string;
  /** Ticket liên kết: đề nghị con tạo từ khiếu nại (CSN03_khieu_nai_co_con, migration 221). */
  relatedTicketId?: string;
};

export const EMPTY_TICKET_DRAFT: TicketDraft = {
  type: 'DN',
  title: '',
  channel: '',
  parentId: '',
  groupCode: '',
  categoryCode: '',
  description: '',
  studentId: '',
  priority: '',
};

export type TicketErrors = Partial<Record<keyof TicketDraft, string>>;

export function validateTicketDraft(
  draft: TicketDraft,
  category: TicketCategory | null,
): TicketErrors {
  const errors: TicketErrors = {};
  if (draft.title.trim() === '') errors.title = 'Nhập tiêu đề.';
  if (draft.channel === '') errors.channel = 'Chọn kênh tiếp nhận.';
  if (draft.parentId === '') errors.parentId = 'Chọn phụ huynh (người gửi).';
  if (draft.categoryCode === '') errors.categoryCode = 'Chọn nhóm con.';
  if (draft.description.trim() === '') errors.description = 'Nhập mô tả.';
  if ((category?.requires_student || needsEnrollment(category)) && draft.studentId === '')
    errors.studentId = 'Nhóm con này bắt buộc chọn học sinh.';
  if (needsEnrollment(category) && !draft.enrollmentId)
    errors.enrollmentId = 'Nhóm con có nghiệp vụ bắt buộc chọn ghi danh.';
  return errors;
}

/**
 * Nghiệp vụ làm trên MỘT ghi danh (chuyển lớp, bảo lưu, dừng học, hoàn phí, chuyển phí): phiếu nghiệp vụ cần biết ghi danh nào,
 * nên ticket phải gắn ghi danh ngay lúc tạo (R-CS-09, R-V2-24; soi UX CSKH 22/12 dòng 8, 13). Cập nhật hồ sơ, đổi lịch không cần.
 */
export const ENROLLMENT_BUSINESS_TYPES: readonly string[] = [
  'CHUYEN_LOP',
  'BAO_LUU',
  'DUNG_HOC',
  'HOAN_PHI',
  'CHUYEN_PHI',
];

export function needsEnrollment(category: TicketCategory | null): boolean {
  return ENROLLMENT_BUSINESS_TYPES.includes(category?.business_type ?? '');
}

/** Nhóm cha của loại ticket đang chọn, và nhóm con của một nhóm. */
export const groupsOf = (all: TicketCategory[], type: string) =>
  all.filter((c) => c.kind === 'GROUP' && c.ticket_type === type);
export const subgroupsOf = (all: TicketCategory[], group: string) =>
  all.filter((c) => c.kind === 'SUBGROUP' && c.parent_code === group);

export function buildCreatePayload(draft: TicketDraft) {
  return {
    ticket_type: draft.type,
    title: draft.title.trim(),
    description: draft.description.trim(),
    channel_code: draft.channel,
    category_code: draft.categoryCode,
    parent_id: draft.parentId,
    ...(draft.studentId !== '' && { student_id: draft.studentId }),
    ...(draft.enrollmentId && { enrollment_id: draft.enrollmentId }),
    ...(draft.classId && { class_id: draft.classId }),
    ...(draft.priority !== '' && { priority_code: draft.priority }),
    ...(draft.relatedTicketId && { related_ticket_id: draft.relatedTicketId }),
  };
}
