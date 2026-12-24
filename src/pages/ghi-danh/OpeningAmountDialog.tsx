// Mig 1099 (Q-192, Chat 21:00 24/12): «Sửa tiền đầu kỳ» của ghi danh nạp (hộp K08). Kế toán nhập tiền còn lại TẠI NGÀY NẠP, không phải số
// hiện tại; hộp hiện các số do máy chủ tính (app.preview_enrollment_opening_amount): tiền đầu kỳ cũ và mới, giờ đầu kỳ, đơn giá, giờ đã học
// sau nạp, tiền còn lại hiện nay (cùng công thức Hoàn học phí). Lý do bắt buộc. Luật và quyền ở máy chủ (app.set_enrollment_opening_amount).
import { useState } from 'react';
import { errorOf } from '../../lib/db';
import { formatMoney, formatNumber, parseMoney } from '../../lib/format';
import { FormDialog } from '../../ui/Dialogs';
import { TextAreaField, TextField } from '../../ui/Field';
import { useToast } from '../../ui/toastContext';
import { useOpeningAmountPreview, useSetOpeningAmount } from './useEnrollmentData';

export function OpeningAmountDialog({
  enrollmentId,
  open,
  onClose,
}: {
  enrollmentId: string;
  open: boolean;
  onClose: () => void;
}) {
  return open ? <Body enrollmentId={enrollmentId} onClose={onClose} /> : null;
}

const dash = <span className="text-fg-muted">—</span>;

function Body({ enrollmentId, onClose }: { enrollmentId: string; onClose: () => void }) {
  const toast = useToast();
  const save = useSetOpeningAmount(enrollmentId);
  const [amountText, setAmountText] = useState('');
  const [reason, setReason] = useState('');
  const [error, setError] = useState<string | null>(null);
  const amount = parseMoney(amountText);
  const preview = useOpeningAmountPreview(enrollmentId, amount);
  const plan = preview.data;
  const previewError = preview.isError ? errorOf(preview.error).message : null;
  const canSubmit =
    amount !== null && plan !== undefined && !preview.isError && reason.trim() !== '';

  async function submit() {
    if (amount === null) return;
    setError(null);
    try {
      const r = await save.mutateAsync({ amount, reason: reason.trim() });
      toast({
        tone: 'success',
        title:
          r.status === 'GIU'
            ? 'Tiền đầu kỳ không đổi'
            : `Đã sửa tiền đầu kỳ: ${formatMoney(r.new_amount)}`,
      });
      onClose();
    } catch (e) {
      setError(errorOf(e).message);
    }
  }

  const row = (label: string, value: React.ReactNode) => (
    <div className="flex justify-between gap-4">
      <dt className="text-fg-muted">{label}</dt>
      <dd className="text-right tabular-nums">{value}</dd>
    </div>
  );

  return (
    <FormDialog
      open
      onOpenChange={(o) => !o && onClose()}
      title="Sửa tiền đầu kỳ"
      confirmLabel="Lưu tiền đầu kỳ"
      cancelLabel="Đóng"
      canSubmit={canSubmit}
      busy={save.isPending}
      error={error}
      onSubmit={() => void submit()}
    >
      <div className="flex flex-col gap-3">
        <p className="text-body">
          Nhập <b>tiền còn lại tại ngày nạp</b> (theo file Học phí), không phải số còn lại hôm nay.
          Hệ thống tự trừ các buổi đã học sau ngày nạp.
        </p>
        <TextField
          label="Tiền đầu kỳ mới (đồng)"
          required
          inputMode="numeric"
          value={amountText}
          error={previewError}
          onChange={(e) => setAmountText(e.target.value)}
        />
        {plan && !preview.isError && (
          <dl className="flex flex-col gap-1 text-body">
            {row('Tiền đầu kỳ cũ', plan.old_amount === null ? dash : formatMoney(plan.old_amount))}
            {row('Tiền đầu kỳ mới', formatMoney(plan.new_amount))}
            {row(
              'Giờ đầu kỳ',
              plan.opening_hours === null ? dash : `${formatNumber(plan.opening_hours)} giờ`,
            )}
            {row('Đơn giá một giờ', plan.unit_price === null ? dash : formatMoney(plan.unit_price))}
            {row('Giờ đã học sau ngày nạp', `${formatNumber(plan.hours_used)} giờ`)}
            {plan.prior_refund > 0 && row('Đã hoàn trước đó', formatMoney(plan.prior_refund))}
            {row(
              'Tiền còn lại hiện nay',
              plan.remaining_now === null ? dash : <b>{formatMoney(plan.remaining_now)}</b>,
            )}
          </dl>
        )}
        {plan?.creates_order && (
          <p className="text-caption text-fg-muted">
            Ghi danh chưa có đơn đầu kỳ: hệ thống tạo đơn đầu kỳ (0 đồng, không sinh công nợ).
            {plan.sets_hours_unknown &&
              ' Giờ đầu kỳ đang là 0 nên ghi danh được gắn dấu «Cần kiểm giờ».'}
          </p>
        )}
        <TextAreaField
          label="Lý do"
          required
          value={reason}
          onChange={(e) => setReason(e.target.value)}
        />
        <p className="text-caption text-fg-muted">
          Không đổi giờ, công nợ hay tiền thu thừa. Lần sửa ghi vào dòng thời gian của đơn đầu kỳ.
        </p>
      </div>
    </FormDialog>
  );
}
