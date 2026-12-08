// TC-04 cột «Xử lý» (canvas TC04): Duyệt chỉ bật khi phiếu đã khớp sao kê (anh duyệt 11:18 08/12), Từ chối luôn có.
// Bấm nút không mở bản ghi; hộp và lệnh gọi máy chủ ở AccountingQueueActions.tsx.
import type { ColumnDef } from '../../list/types';
import { Button } from '../../ui/Button';
import type { ReceiptRow } from './receiptTypes';

export type QueueAction = { kind: 'approve' | 'reject'; row: ReceiptRow };

/** Cột «Xử lý»: Duyệt (chỉ bật khi Đã khớp sao kê), Từ chối. Bấm nút không mở bản ghi. */
export function accountingActionColumn(
  onAction: (action: QueueAction) => void,
): ColumnDef<ReceiptRow> {
  return {
    key: 'queue_actions',
    label: 'Xử lý',
    defaultVisible: true,
    render: (r) => (
      <div className="flex gap-2">
        <Button
          variant="primary"
          disabled={!r.bank_matched}
          title={r.bank_matched ? undefined : 'Chưa khớp sao kê: mở phiếu để đối chiếu'}
          aria-label={`Duyệt phiếu thu ${r.code}`}
          onClick={(e) => {
            e.stopPropagation();
            onAction({ kind: 'approve', row: r });
          }}
        >
          Duyệt
        </Button>
        <Button
          aria-label={`Từ chối phiếu thu ${r.code}`}
          onClick={(e) => {
            e.stopPropagation();
            onAction({ kind: 'reject', row: r });
          }}
        >
          Từ chối
        </Button>
      </div>
    ),
  };
}
