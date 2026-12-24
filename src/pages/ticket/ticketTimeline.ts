// Đổi dòng nhật ký ticket (app.get_ticket) thành mục dòng thời gian của khuôn Chatter (CSN-03).
import type { ChatterEntry } from '../../ui/Chatter';
import type { TicketEvent } from './ticketTypes';

export function ticketTimeline(
  events: TicketEvent[],
  statusName: (code: string | null) => string,
  priorityName: (code: string) => string = (code) => code,
): ChatterEntry[] {
  // Mới nhất lên đầu, như các bản ghi khác.
  return [...events].reverse().map((e): ChatterEntry => {
    const author = e.created_by_name ?? 'Hệ thống';
    if (e.event_type === 'GHI_CHU') {
      return {
        kind: 'note',
        id: e.id,
        at: e.created_at,
        author,
        body: e.note ?? '',
        mentions: [],
      };
    }
    const text =
      e.event_type === 'TAO'
        ? 'Tạo ticket.'
        : e.event_type === 'GIAO'
          ? 'Giao ticket.'
          : e.event_type === 'DOI_TRANG_THAI'
            ? `Đổi trạng thái: ${statusName(e.from_status)} → ${statusName(e.to_status)}.`
            : e.event_type === 'DOI_NHOM_CON'
              ? 'Đổi nhóm con.'
              : e.event_type === 'SUA_KHIEU_NAI'
                ? 'Cập nhật phần riêng của khiếu nại.'
                : e.event_type === 'NANG_CAP'
                  ? 'Nâng cấp khiếu nại.'
                  : 'Đổi mức độ.';
    // Tester 24/12: DB ghi mã mức độ («THUONG → KHAN. Lý do: …»); hiện tên mức độ, giữ phần lý do.
    const note =
      e.event_type === 'DOI_MUC_DO' && e.note
        ? e.note.replace(
            /^([A-Z0-9_]+) → ([A-Z0-9_]+)/,
            (_m, from: string, to: string) => `${priorityName(from)} → ${priorityName(to)}`,
          )
        : e.note;
    return {
      kind: 'system',
      id: e.id,
      at: e.created_at,
      author,
      // SUA_TICKET (migration 765): ghi chú đã là câu đủ («Sửa tiêu đề, phương án.»), không thêm tiền tố.
      text:
        e.event_type === 'SUA_TICKET' ? (e.note ?? 'Sửa ticket.') : note ? `${text} ${note}` : text,
    };
  });
}
