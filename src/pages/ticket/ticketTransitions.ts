// Cặp chuyển trạng thái ticket hợp lệ (luật AS-02, R-V2-23), chép từ app.change_ticket_status (bản mới nhất: mig 953).
// Giao diện chỉ dùng để khoá bước sai cặp trên thanh trạng thái (Soi UX CSKH dòng 9, Chat 14:53 23/12); hàm DB vẫn là
// nơi chặn thật. Bài ticketTransitions.test.ts đối bảng này với migration mới nhất định nghĩa hàm: đổi một bên thì
// bài trượt.

export const TICKET_TRANSITIONS: readonly (readonly [string, string])[] = [
  ['MOI', 'DA_GIAO'],
  ['MOI', 'DA_HUY'],
  ['DA_GIAO', 'DANG_XU_LY'],
  ['DA_GIAO', 'DA_HUY'],
  ['DANG_XU_LY', 'CHO_THONG_TIN'],
  ['DANG_XU_LY', 'DA_XU_LY'],
  ['DANG_XU_LY', 'DA_HUY'],
  ['CHO_THONG_TIN', 'DANG_XU_LY'],
  ['CHO_THONG_TIN', 'DA_HUY'],
  ['DA_XU_LY', 'DA_DONG'],
  ['DA_XU_LY', 'DANG_XU_LY'],
  ['DA_XU_LY', 'DA_HUY'],
  ['DA_DONG', 'DANG_XU_LY'],
];

export function canMoveTicket(from: string, to: string): boolean {
  return TICKET_TRANSITIONS.some(([a, b]) => a === from && b === to);
}

/**
 * Lý do không bấm được một bước (undefined khi bấm được hoặc là bước hiện tại). Câu nói bước phải làm trước,
 * thay cho lỗi chung của máy chủ sau khi đã điền hộp thoại.
 */
export function ticketStepLockedReason(
  from: string,
  to: string,
  nameOf: (code: string) => string,
): string | undefined {
  if (from === to || canMoveTicket(from, to)) return undefined;
  if (from === 'DA_HUY') return 'Ticket đã huỷ, không đổi trạng thái được.';
  if (from === 'DA_DONG') return 'Ticket đã đóng: bấm «Mở lại» để xử lý tiếp.';
  if (to === 'DA_DONG')
    return `Chuyển sang «${nameOf('DA_XU_LY')}» (ghi kết quả) trước rồi mới đóng.`;
  if (from === 'MOI') return 'Giao ticket (chọn đội, người phụ trách) trước.';
  return `Từ «${nameOf(from)}» chưa chuyển thẳng sang «${nameOf(to)}» được.`;
}
