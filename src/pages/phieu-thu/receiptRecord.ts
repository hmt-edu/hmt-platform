// Phần thuần của trang Phiếu thu (TC-02): chữ lý do, dữ liệu nháp để sửa, kiểm ô trước khi gửi. Luật tiền, quyền, trạng thái do hàm DB kiểm.
import type { ReceiptEvent, ReceiptInput, ReceiptRecord, ReceiptStatus } from './receiptTypes';

/** Bước của thanh tình trạng (chỉ đọc): Nháp, Đã gửi, Chờ kế toán, Đã duyệt; Huỷ thì thêm bước Huỷ. */
export function receiptSteps(status: ReceiptStatus, openingDebt = false): ReceiptStatus[] {
  // Phiếu thu nợ đầu kỳ không qua bước quản lý (R-V2-15; canvas TC02_no_dau_ky_*): Nháp → Chờ kế toán → Đã duyệt.
  if (openingDebt)
    return status === 'HUY' ? ['NHAP', 'CHO_KE_TOAN', 'HUY'] : ['NHAP', 'CHO_KE_TOAN', 'DA_DUYET'];
  return status === 'HUY'
    ? ['NHAP', 'DA_GUI', 'CHO_KE_TOAN', 'HUY']
    : ['NHAP', 'DA_GUI', 'CHO_KE_TOAN', 'DA_DUYET'];
}

/** Nháp để sửa, lấy từ bản ghi (số tiền là số đồng). */
export type ReceiptDraft = {
  amount: number | null;
  paymentMethod: string;
  paidOn: string;
  txnRef: string;
  receiverId: string;
  receiverName: string;
  collectBranchId: string;
  targetLineId: string;
  note: string;
};

export function draftOf(r: ReceiptRecord): ReceiptDraft {
  return {
    amount: r.amount,
    paymentMethod: r.payment_method_code,
    paidOn: r.paid_on,
    txnRef: r.txn_ref ?? '',
    receiverId: r.receiver_id ?? '',
    receiverName: r.receiver_name ?? '',
    collectBranchId: r.collect_branch_id,
    targetLineId: r.target_line_id ?? '',
    note: r.note ?? '',
  };
}

export function inputOf(d: ReceiptDraft): ReceiptInput {
  return {
    amount: d.amount ?? 0,
    payment_method_code: d.paymentMethod,
    txn_ref: d.txnRef.trim() === '' ? null : d.txnRef.trim(),
    paid_on: d.paidOn,
    collect_branch_id: d.collectBranchId,
    receiver_id: d.receiverId === '' ? null : d.receiverId,
    target_line_id: d.targetLineId === '' ? null : d.targetLineId,
    note: d.note.trim() === '' ? null : d.note.trim(),
  };
}

/** Lý do gửi hàm từ chối, huỷ: tên lý do, kèm ghi chú nếu có ("Sai chứng từ: ghi chú"). */
export function reasonText(reasonName: string, note: string): string {
  const extra = note.trim();
  return extra === '' ? reasonName : `${reasonName}: ${extra}`;
}

export const EVENT_TEXT: Record<string, string> = {
  TAO: 'Tạo phiếu thu',
  SUA: 'Sửa phiếu',
  GUI: 'Trình quản lý duyệt',
  DUYET_QL: 'Quản lý duyệt',
  TU_DUYET_QL: 'Trưởng cơ sở tự duyệt',
  DUYET_KT: 'Kế toán duyệt',
  TU_CHOI: 'Từ chối',
  HUY: 'Huỷ phiếu thu',
  CHUYEN_NGUOI_DUYET: 'Chuyển người duyệt',
};

/** Dòng nhắc cho chính người duyệt bước quản lý (canvas TC17_duyet); người khác thì null để hiện dòng «chờ … duyệt». */
export function approverHint(canApprove: boolean, canReject: boolean): string | null {
  if (!canApprove) return null;
  return `Phiếu chờ bạn duyệt. Kiểm tra rồi bấm Duyệt (chuyển Kế toán)${canReject ? ' hoặc Từ chối' : ''}.`;
}

/** Nhãn đóng khung theo tình trạng: chỉ phiếu đã duyệt in sạch. */
/**
 * Soi UX BH-L1 (dòng 16): chỉ phiếu Đã duyệt mới là «Biên nhận». Trước đó nút và bản in ghi «Phiếu đề nghị thu» (kèm dấu BẢN NHÁP,
 * CHỜ DUYỆT, ĐÃ HUỶ), để nhân viên không đưa phụ huynh giấy như biên nhận khi Kế toán chưa xác nhận tiền vào.
 */
export function receiptPrintLabels(status: ReceiptStatus): {
  button: string;
  title: string;
  subtitle: string;
} {
  return status === 'DA_DUYET'
    ? { button: 'In biên nhận', title: 'BIÊN NHẬN', subtitle: 'Xác nhận đã nhận tiền học phí' }
    : {
        button: 'In phiếu đề nghị thu',
        title: 'PHIẾU ĐỀ NGHỊ THU',
        subtitle: 'Chưa xác nhận đã nhận tiền',
      };
}

export function receiptStamp(status: ReceiptStatus): string | null {
  if (status === 'NHAP') return 'BẢN NHÁP';
  if (status === 'DA_GUI' || status === 'CHO_KE_TOAN') return 'CHỜ DUYỆT';
  if (status === 'HUY') return 'ĐÃ HUỶ';
  return null;
}

/** Lần từ chối gần nhất của phiếu đang Nháp (sự kiện TU_CHOI), kèm vị trí trong lịch sử; phiếu không phải Nháp hoặc chưa từng bị từ chối thì null. */
export function lastRejection(
  record: Pick<ReceiptRecord, 'status_code' | 'events'>,
): { event: ReceiptEvent; index: number } | null {
  if (record.status_code !== 'NHAP') return null;
  for (let i = record.events.length - 1; i >= 0; i--) {
    const e = record.events[i];
    if (e && e.event_code === 'TU_CHOI') return { event: e, index: i };
  }
  return null;
}

/** Phiếu bị từ chối rồi đã có lần sửa (sự kiện SUA) sau lần từ chối cuối (R-TIEN-06, Q-58). Chưa từng bị từ chối thì sai. */
export function editedSinceRejection(
  record: Pick<ReceiptRecord, 'status_code' | 'events'>,
): boolean {
  const rejection = lastRejection(record);
  return (
    rejection !== null &&
    record.events.some((e, i) => i > rejection.index && e.event_code === 'SUA')
  );
}

/** Lần từ chối cuối do Kế toán (phiếu đang Chờ kế toán lúc bị từ chối): hộp xác nhận nhắc "Trình lại sẽ đi từ bước quản lý duyệt". */
export function rejectedByAccountant(
  record: Pick<ReceiptRecord, 'status_code' | 'events'>,
): boolean {
  return lastRejection(record)?.event.from_status === 'CHO_KE_TOAN';
}

/** Soi UX BH dòng 13 (UX-G03, phần Phiếu thu): «Trình quản lý» → «Duyệt (chuyển Kế toán)» → «Duyệt phiếu thu» từng hiện cùng một chỗ,
 *  bấm đúp là qua luôn bước sau. Người đang xem có nút duyệt thì chỗ đầu hàng là chữ trạng thái, nút duyệt lùi sang phải. Khác: null. */
export function approveSpotNote(
  record: Pick<ReceiptRecord, 'status_code' | 'approval_route' | 'is_opening_debt'>,
  canApprove: boolean,
): string | null {
  if (!canApprove) return null;
  if (record.status_code === 'DA_GUI')
    return `Đã trình · chờ ${record.approval_route === 'TRUONG_CS' ? 'Trưởng cơ sở' : 'quản lý'} duyệt`;
  if (record.status_code === 'CHO_KE_TOAN')
    return record.is_opening_debt
      ? 'Đã gửi · chờ Kế toán duyệt'
      : 'Quản lý đã duyệt · chờ Kế toán duyệt';
  return null;
}

/** Hộp duyệt: người duyệt cũng là người lập phiếu thì nói rõ (Soi UX BH dòng 13). */
export function approvingOwnReceipt(
  record: Pick<ReceiptRecord, 'created_by'>,
  meId: string | null | undefined,
): boolean {
  return !!meId && record.created_by === meId;
}
