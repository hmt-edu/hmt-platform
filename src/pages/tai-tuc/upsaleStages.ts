// Hàm thuần cho bản ghi phiếu tái tục (TT-02). Không tính giờ hay tiền: chỉ đọc lại dữ liệu máy chủ đã trả.
import type { UpsaleEvent, UpsaleOrderRow } from './upsaleTypes';

/** Giai đoạn «Không tái tục»: nhánh rẽ, vẽ ngoài dải bước chính của thanh giai đoạn. */
export const NO_RENEW_STAGE = 'L5';

/** Campaign: tháng/năm («03/2027») của ngày hết giờ dự kiến (yyyy-mm-dd); chưa có ngày thì trống. */
export function monthOf(date: string | null): string {
  return date ? `${date.slice(5, 7)}/${date.slice(0, 4)}` : '';
}

/** Ngày giao: lần «Giao người phụ trách» mới nhất trong lịch sử phiếu (máy chủ trả theo thứ tự cũ trước). */
export function lastAssignedAt(events: UpsaleEvent[]): string | null {
  return events.filter((e) => e.event_type === 'GIAO').at(-1)?.created_at ?? null;
}

/** Đơn còn sống của phiếu (khác Huỷ). R-GD-13 không giới hạn số đơn trên một phiếu, nên đây chỉ để nhắc, không chặn
 *  (Soi UX CSKH vòng hai dòng 1: phiếu L8 đã có đơn mà «Tạo đơn» vẫn là nút chính, dễ tạo đơn trùng). */
export function liveOrders(orders: UpsaleOrderRow[] | undefined): UpsaleOrderRow[] {
  return (orders ?? []).filter((o) => o.status_code !== 'HUY');
}
