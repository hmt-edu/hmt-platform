// «Cần kiểm giờ» ở khối Quỹ giờ của hồ sơ ghi danh (Q-192, mig 1097, 1098). Dựng bằng khuôn có sẵn như «Lệch lịch» (ScheduleOffNotice):
// dải cảnh báo, nhãn, dòng số giờ của file cũ, nút «Đã kiểm» mở hộp ghi chú bắt buộc. Điều chỉnh giờ không gỡ dấu; chỉ nút này gỡ.
// Quyền như Điều chỉnh giờ (Trưởng cơ sở, Kế toán); luật và quyền kiểm ở máy chủ (app.mark_enrollment_hours_checked), giao diện hiện lỗi có mã.
import { useState } from 'react';
import { errorOf } from '../../lib/db';
import { formatDateTime } from '../../lib/format';
import { Button } from '../../ui/Button';
import { FormDialog } from '../../ui/Dialogs';
import { TextAreaField } from '../../ui/Field';
import { Alert } from '../../ui/Feedback';
import { useToast } from '../../ui/toastContext';
import type { HoursCheck } from './enrollTypes';
import { fileHoursText } from './enrollLogic';
import { useMarkHoursChecked } from './useEnrollmentData';

export function HoursCheckNotice({
  enrollmentId,
  check,
  canCheck,
}: {
  enrollmentId: string;
  check: HoursCheck;
  /** Có quyền như Điều chỉnh giờ: không có thì chỉ đọc cảnh báo. */
  canCheck: boolean;
}) {
  const [open, setOpen] = useState(false);
  const fileLine = fileHoursText(check.file_hours_left);
  if (!check.needed) {
    // Đã kiểm: một dòng chữ phụ để tra lại, không còn cảnh báo.
    return (
      <p className="text-caption text-fg-muted">
        Đã kiểm giờ
        {check.checked_by_name ? ` · ${check.checked_by_name}` : ''}
        {check.checked_at ? ` · ${formatDateTime(check.checked_at)}` : ''}
        {check.checked_note ? ` · ${check.checked_note}` : ''}
        {` · ${fileLine}`}
      </p>
    );
  }
  return (
    <>
      <Alert tone="warning" title="Cần kiểm giờ">
        <p>
          Ghi danh nạp từ dữ liệu cũ, giờ chưa chắc đúng. {fileLine}. Sổ giờ đang ghi theo số đã
          nạp. Điều chỉnh giờ không gỡ dấu này; đối lại xong thì bấm «Đã kiểm».
        </p>
        {canCheck && (
          <div className="mt-2">
            <Button variant="primary" onClick={() => setOpen(true)}>
              Đã kiểm
            </Button>
          </div>
        )}
      </Alert>
      {open && <CheckDialog enrollmentId={enrollmentId} onClose={() => setOpen(false)} />}
    </>
  );
}

function CheckDialog({ enrollmentId, onClose }: { enrollmentId: string; onClose: () => void }) {
  const toast = useToast();
  const mark = useMarkHoursChecked(enrollmentId);
  const [note, setNote] = useState('');
  const [error, setError] = useState<string | null>(null);
  async function submit() {
    setError(null);
    try {
      await mark.mutateAsync(note.trim());
      toast({ tone: 'success', title: 'Đã kiểm giờ' });
      onClose();
    } catch (e) {
      setError(errorOf(e).message);
    }
  }
  return (
    <FormDialog
      open
      onOpenChange={(o) => !o && onClose()}
      title="Đã kiểm giờ"
      confirmLabel="Đã kiểm"
      cancelLabel="Đóng"
      canSubmit={note.trim() !== ''}
      busy={mark.isPending}
      error={error}
      onSubmit={() => void submit()}
    >
      <div className="flex flex-col gap-3">
        <p className="text-body">
          Xác nhận giờ của ghi danh đã đối lại. Giờ đầu kỳ được chốt theo sổ giờ hiện tại (gồm các
          lần Điều chỉnh giờ); có đơn đầu kỳ thì số giờ của dòng đơn ghi theo số này. Dấu «Cần kiểm
          giờ» được gỡ và có nhật ký.
        </p>
        <TextAreaField
          label="Ghi chú (đã đối với gì)"
          required
          value={note}
          onChange={(e) => setNote(e.target.value)}
        />
      </div>
    </FormDialog>
  );
}
