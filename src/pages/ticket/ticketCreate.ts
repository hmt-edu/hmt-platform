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
  if (category?.requires_student && draft.studentId === '')
    errors.studentId = 'Nhóm con này bắt buộc chọn học sinh.';
  // Ghi danh KHÔNG chặn khi tạo ticket (Chat chốt 23:18 22/12, phương án b): luật bắt buộc ghi danh nằm ở bước tạo phiếu nghiệp vụ.
  return errors;
}

/**
 * Nghiệp vụ làm trên MỘT ghi danh (chuyển lớp, bảo lưu, dừng học, hoàn phí, chuyển phí): phiếu nghiệp vụ sẽ cần ghi danh, nên form
 * nhắc chọn ngay lúc tạo ticket (R-CS-09; soi UX CSKH 22/12 dòng 8, 13), không chặn (Chat 23:18). Cập nhật hồ sơ, đổi lịch không nhắc.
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

/** Chữ mờ ô Mức độ khi chưa chọn: «Thường (theo nhóm con)»; chưa chọn nhóm con thì «Chọn nhóm con trước» (Soi UX CS-03 dòng 15). */
export function priorityPlaceholder(defaultName: string | null | undefined): string {
  // Soi UX CSKH 15 (tester 24/12): chưa chọn nhóm con thì chưa có mức để nói; chỉ người dùng chọn nhóm con trước.
  return defaultName ? `${defaultName} (theo nhóm con)` : 'Chọn nhóm con trước';
}
