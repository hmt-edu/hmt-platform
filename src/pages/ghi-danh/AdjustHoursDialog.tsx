// GD-05 Điều chỉnh giờ (hộp thoại K08): thêm một dòng điều chỉnh vào sổ giờ, giờ khác 0 (dương thêm, âm bớt), bắt buộc lý do (danh mục "Lý do điều chỉnh giờ"),
// ghi chú bắt buộc khi lý do "Khác". Sổ giờ chỉ thêm dòng, không sửa dòng cũ (R-GD-04); không để quỹ âm khi bớt (R-GD-18). Luật do máy chủ quyết
// (app.adjust_enrollment_hours); Ghi danh · Duyệt (Trưởng cơ sở, Admin) hoặc Kế toán · Duyệt (Kế toán). Theo canvas 9933 (GD05_dieu_chinh): chọn Cộng giờ hoặc Trừ giờ, nhập số dương, nút «Xác nhận». Lý do vẫn chọn từ danh mục (luật), không phải ô chữ tự do như khung.
import { useState } from 'react';
import { errorOf } from '../../lib/db';
import { formatNumber } from '../../lib/format';
import { FormDialog } from '../../ui/Dialogs';
import { Field, TextAreaField, TextField } from '../../ui/Field';
import { OptionalSelect } from '../../ui/OptionalSelect';
import { useToast } from '../../ui/toastContext';
import { useLeadCatalogs } from '../lead/useCatalogs';
import { useAccess } from '../../nav/AccessContext';
import { adjustHoursError, parseHours } from './enrollLogic';
import { useAdjustHours, useAdjustMaxHours } from './useEnrollmentData';

export function AdjustHoursDialog({
  enrollmentId,
  branchCode,
  remaining,
  open,
  onClose,
}: {
  enrollmentId: string;
  /** Cơ sở của ghi danh: trần giờ mỗi lần đọc theo cơ sở. */
  branchCode: string;
  remaining: number;
  open: boolean;
  onClose: () => void;
}) {
  // Khoá theo lần mở để dựng lại trạng thái nhập, không dùng effect.
  return open ? (
    <Body
      enrollmentId={enrollmentId}
      branchCode={branchCode}
      remaining={remaining}
      onClose={onClose}
    />
  ) : null;
}

function Body({
  enrollmentId,
  branchCode,
  remaining,
  onClose,
}: {
  enrollmentId: string;
  branchCode: string;
  remaining: number;
  onClose: () => void;
}) {
  const access = useAccess();
  const branchId = access.allBranches.find((b) => b.code === branchCode)?.id;
  const maxPerCall = useAdjustMaxHours(branchId).data ?? null;
  const toast = useToast();
  const catalogs = useLeadCatalogs();
  const adjust = useAdjustHours(enrollmentId);
  const [subtract, setSubtract] = useState(false);
  const [hoursText, setHoursText] = useState('');
  const [reason, setReason] = useState('');
  const [note, setNote] = useState('');
  const [error, setError] = useState<string | null>(null);
  // Dấu do lựa chọn Cộng/Trừ quyết định nên ô số chỉ nhận số dương.
  const amount = parseHours(hoursText);
  const negative = amount !== null && amount < 0;
  const hours = amount === null || negative ? null : subtract ? -amount : amount;
  // Kiểm ngay tại ô: vượt trần mỗi lần, trừ quá quỹ (Soi UX GD-02 dòng 31, 32).
  const amountError = negative
    ? 'Nhập số dương, muốn bớt giờ thì chọn Trừ giờ.'
    : adjustHoursError(amount, subtract, remaining, maxPerCall);
  const needsNote = reason !== '' && catalogs.requiresNote('HOURS_ADJUST_REASON', reason);
  const canSubmit =
    hours !== null && amountError === null && reason !== '' && (!needsNote || note.trim() !== '');

  async function submit() {
    if (hours === null) return;
    setError(null);
    try {
      const balance = await adjust.mutateAsync({
        hours,
        reason,
        note: note.trim() === '' ? null : note.trim(),
      });
      toast({ tone: 'success', title: `Đã điều chỉnh giờ. Còn lại ${formatNumber(balance)} giờ` });
      onClose();
    } catch (e) {
      setError(errorOf(e).message);
    }
  }

  return (
    <FormDialog
      open
      onOpenChange={(o) => !o && onClose()}
      title="Điều chỉnh giờ"
      // Nút nói rõ việc sẽ làm (Soi UX GD-02 dòng 36): «Cộng 5 giờ», «Trừ 2,5 giờ».
      confirmLabel={
        amount !== null && amount > 0
          ? `${subtract ? 'Trừ' : 'Cộng'} ${formatNumber(amount)} giờ`
          : 'Xác nhận'
      }
      cancelLabel="Đóng"
      canSubmit={canSubmit}
      busy={adjust.isPending}
      error={error}
      onSubmit={() => void submit()}
    >
      <div className="flex flex-col gap-3">
        <p className="text-body">
          Quỹ giờ hiện còn <b>{formatNumber(remaining)} giờ</b>.
        </p>
        <fieldset className="flex gap-4">
          <legend className="sr-only">Loại điều chỉnh</legend>
          {[
            { value: false, label: 'Cộng giờ' },
            { value: true, label: 'Trừ giờ' },
          ].map((o) => (
            <label key={o.label} className="flex min-h-target items-center gap-2">
              <input
                type="radio"
                name="adjust-direction"
                checked={subtract === o.value}
                onChange={() => setSubtract(o.value)}
              />
              {o.label}
            </label>
          ))}
        </fieldset>
        <TextField
          label="Số giờ"
          required
          inputMode="decimal"
          value={hoursText}
          // Soi UX Đào tạo dòng 154: đang báo lỗi thì không hiện thêm dòng gợi ý cùng chữ «Tối đa … giờ mỗi lần».
          help={
            maxPerCall !== null && !amountError
              ? `Tối đa ${formatNumber(maxPerCall)} giờ mỗi lần.`
              : undefined
          }
          error={amountError}
          onChange={(e) => setHoursText(e.target.value)}
        />
        {/* Soi UX GD-02 dòng 36: nhãn «Lý do» nhìn thấy, có dấu bắt buộc. */}
        <Field label="Lý do" required>
          {(f) => (
            <OptionalSelect
              label="Lý do"
              value={reason}
              onChange={setReason}
              options={catalogs.options('HOURS_ADJUST_REASON')}
              placeholder="Chọn lý do"
              {...f}
            />
          )}
        </Field>
        <TextAreaField
          label="Ghi chú"
          required={needsNote}
          value={note}
          onChange={(e) => setNote(e.target.value)}
        />
        <p className="text-caption text-fg-muted">
          Hệ thống ghi thêm <b>một dòng mới</b> vào sổ giờ (dòng ngược dấu), không sửa dòng cũ.
          {hours !== null && amountError === null && (
            <>
              {' '}
              Quỹ sau điều chỉnh: {formatNumber(remaining)} → {formatNumber(remaining + hours)} giờ.
            </>
          )}{' '}
          Muốn chuyển giờ sang ghi danh khác, tạo ticket Đề nghị nhóm “Chuyển phí”.
        </p>
      </div>
    </FormDialog>
  );
}
