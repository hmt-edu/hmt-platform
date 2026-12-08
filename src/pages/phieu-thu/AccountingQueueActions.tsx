// TC-04 Hàng chờ kế toán duyệt: cột «Xử lý» (canvas TC04) và hai hộp Duyệt, Từ chối ngay trên dòng.
// Gọi đúng hai hàm của TC-05 (approve_receipt_accounting, reject_receipt); máy chủ kiểm quyền và trạng thái, giao diện không lặp luật.
// Nút «Duyệt» chỉ bật khi phiếu đã khớp sao kê (anh duyệt 11:18 08/12); chưa khớp thì mở phiếu để đối chiếu như cũ.
import { useState } from 'react';
import { errorOf, useDb } from '../../lib/db';
import { formatDate, formatMoney } from '../../lib/format';
import { Checkbox } from '../../ui/Field';
import { FormDialog, ReasonDialog, Summary } from '../../ui/Dialogs';
import { useToast } from '../../ui/toastContext';
import type { LeadCatalogs } from '../lead/useCatalogs';
import { reasonText } from './receiptRecord';
import type { QueueAction } from './accountingQueueColumn';
import { approveReceiptAccounting, rejectReceipt } from './useReceiptData';

/** Hai hộp của cột «Xử lý»: cùng chữ và cùng hàm với hộp duyệt, từ chối ở bản ghi phiếu thu (TC-05). */
export function AccountingQueueDialogs({
  action,
  onClose,
  onDone,
  catalogs,
}: {
  action: QueueAction | null;
  onClose: () => void;
  onDone: () => void;
  catalogs: LeadCatalogs;
}) {
  const supabase = useDb();
  const toast = useToast();
  const [checked, setChecked] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const row = action?.row;
  const close = () => {
    if (busy) return;
    setChecked(false);
    setError(null);
    onClose();
  };
  const run = (call: Promise<unknown>, title: string) => {
    setBusy(true);
    setError(null);
    call
      .then(() => {
        setBusy(false);
        setChecked(false);
        onClose();
        onDone();
        toast({ title });
      })
      .catch((e: unknown) => {
        setBusy(false);
        setError(errorOf(e).message);
      });
  };
  return (
    <>
      <FormDialog
        open={action?.kind === 'approve'}
        onOpenChange={(o) => !o && close()}
        title={row ? `Duyệt phiếu thu ${row.code} (kế toán)` : ''}
        confirmLabel="Xác nhận duyệt"
        cancelLabel="Quay lại"
        canSubmit={checked}
        busy={busy}
        error={error}
        onSubmit={() => {
          if (row)
            run(
              approveReceiptAccounting(supabase, row.id),
              'Đã duyệt phiếu thu, tiền đã ghi nhận.',
            );
        }}
      >
        {row && (
          <Summary
            rows={[
              { label: 'Phiếu thu', value: row.code },
              {
                label: row.order_id ? 'Đơn hàng' : 'Loại phiếu',
                value: row.order_code ?? 'Thu nợ đầu kỳ',
              },
              { label: 'Phụ huynh', value: row.parent_name },
              { label: 'Người lập', value: row.created_by_name ?? '—' },
              { label: 'Cơ sở thu tiền', value: row.collect_branch_code },
              {
                label: 'Số tiền',
                value: (
                  <span className="tabular">
                    {formatMoney(row.amount)}
                    {row.payment_method ? ` · ${row.payment_method}` : ''}
                  </span>
                ),
              },
              { label: 'Ngày nhận', value: formatDate(row.paid_on) },
              { label: 'Mã giao dịch', value: row.txn_ref ?? '—' },
            ]}
          />
        )}
        <Checkbox
          label="Đã kiểm tra số tiền, hình thức nhận và đơn hàng của phiếu"
          checked={checked}
          onChange={(e) => setChecked(e.target.checked)}
        />
        <p className="text-caption text-fg-muted">
          Khi duyệt: tiền được ghi nhận và chia về các dòng đơn, sinh khoản tiền vào. Không hoàn tác
          bằng nút.
        </p>
      </FormDialog>
      <ReasonDialog
        open={action?.kind === 'reject'}
        onOpenChange={(o) => !o && close()}
        title="Từ chối phiếu thu"
        description={
          row
            ? `Phiếu thu ${row.code} · ${formatMoney(row.amount)}. Phiếu về Nháp để người lập sửa; Trình lại thì đi lại từ bước quản lý.`
            : undefined
        }
        options={catalogs.optionsFor('REJECT_REASON', 'PHIEU_THU').map((o) => ({
          value: o.value,
          label: o.label,
          needsNote: catalogs.requiresNote('REJECT_REASON', o.value),
        }))}
        reasonLabel="Lý do từ chối"
        noteLabel="Ghi chú"
        notePlaceholder="Nêu rõ cần sửa gì"
        confirmLabel="Từ chối"
        confirmIcon="close"
        cancelLabel="Không"
        busy={busy}
        error={error}
        onConfirm={(r) => {
          if (!row) return;
          const name = catalogs.name('REJECT_REASON', r.option) ?? r.option;
          run(
            rejectReceipt(supabase, row.id, reasonText(name, r.note)),
            'Đã từ chối, phiếu về Nháp.',
          );
        }}
      />
    </>
  );
}
