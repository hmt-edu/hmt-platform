// Phần riêng khiếu nại sửa chung chế độ Sửa của trang ticket (Soi UX CSKH dòng 34, khung SOI2_CS07_sua): giá trị ban đầu
// từ ticket, và gói gửi app.update_ticket_complaint chỉ gồm khoá có đổi (hàm DB: khoá nào có mới đổi, ô trống là xoá).
import type { TicketDetail } from './ticketTypes';

export type ComplaintDraft = {
  accused: string;
  /** Ngày xảy ra, dạng yyyy-mm-dd; rỗng là chưa có. */
  date: string;
  wish: string;
  cause: string;
  compensation: string;
};

type ComplaintSource = Pick<
  TicketDetail,
  'accused_user_id' | 'complaint_date' | 'customer_wish' | 'root_cause' | 'compensation_note'
>;

export function complaintOf(t: ComplaintSource): ComplaintDraft {
  return {
    accused: t.accused_user_id ?? '',
    date: t.complaint_date ?? '',
    wish: t.customer_wish ?? '',
    cause: t.root_cause ?? '',
    compensation: t.compensation_note ?? '',
  };
}

/** Gói gửi máy chủ: chỉ khoá có đổi; null khi không đổi gì (không gọi hàm, không sinh dòng nhật ký). */
export function complaintPatch(
  initial: ComplaintDraft,
  draft: ComplaintDraft,
): Record<string, string | null> | null {
  const patch: Record<string, string | null> = {};
  if (draft.accused !== initial.accused)
    patch.accused_user_id = draft.accused === '' ? null : draft.accused;
  if (draft.date !== initial.date) patch.complaint_date = draft.date === '' ? null : draft.date;
  if (draft.wish !== initial.wish) patch.customer_wish = draft.wish;
  if (draft.cause !== initial.cause) patch.root_cause = draft.cause;
  if (draft.compensation !== initial.compensation) patch.compensation_note = draft.compensation;
  return Object.keys(patch).length > 0 ? patch : null;
}
