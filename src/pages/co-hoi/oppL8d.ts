// L8D «Đã chốt – đơn trên Sheet» (mig 850, ngoại lệ R-CRM-17): sale chọn tay khi cơ hội ở L8, chưa có đơn còn sống, cơ sở bật tham số.
// Giao diện chỉ gợi ý (nút mờ kèm lý do); hàm set_opportunity_l8d kiểm lại mọi luật.
import type { OppRecord } from './oppTypes';

export const L8D_CODE = 'L8D';

export type L8dReason = { ok: true } | { ok: false; reason: string };

type Ctx = Pick<OppRecord, 'stage_code' | 'substage_code' | 'record_status' | 'sales_documents'>;

/** Nút «Chọn L8D» có dùng được không. `enabled` = tham số của cơ sở; `null` = chưa đọc được. */
export function l8dReason(record: Ctx, enabled: boolean | null, canEdit: boolean): L8dReason {
  if (record.record_status === 'DA_GOP')
    return { ok: false, reason: 'Cơ hội đã gộp vào bản khác, chỉ xem được.' };
  if (record.stage_code !== 'L8') return { ok: false, reason: 'Chỉ chọn khi cơ hội ở L8.' };
  if (!canEdit) return { ok: false, reason: 'Bạn không có quyền sửa cơ hội này.' };
  if (enabled !== true)
    return { ok: false, reason: 'Cơ sở này chưa bật «Đã chốt – đơn trên Sheet».' };
  // Đã có đơn trên hệ thống (mã DH-…) thì nhóm con L8 theo tiến độ đơn; máy chủ kiểm lại cả đơn đã huỷ.
  if (
    (record.sales_documents ?? []).some((c) => c.startsWith('DH-')) ||
    record.substage_code === 'L8B' ||
    record.substage_code === 'L8C'
  )
    return { ok: false, reason: 'Cơ hội đã có đơn hàng trên hệ thống.' };
  return { ok: true };
}

/** Lỗi ô ngày chốt: bắt buộc, không ở tương lai. `today` dạng yyyy-mm-dd (giờ Việt Nam). */
export function l8dDateError(closedOn: string, today: string): string | null {
  if (closedOn === '') return 'Cần nhập ngày chốt.';
  if (closedOn > today) return 'Ngày chốt không được ở tương lai.';
  return null;
}
