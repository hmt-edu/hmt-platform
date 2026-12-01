// «Lệch lịch» ở bản ghi Ghi danh (D2b, Chat 06:42 02/12: dựng bằng khuôn có sẵn, CHƯA ĐỐI CHIẾU KHUNG vì Design chưa vẽ): dải cảnh báo kèm hai cách xử lý.
// Cờ lưu sẵn ở app.enrollment_class (mig 781), đọc qua app.enrollment_list (mig 784). Không tự đổi ngày vào lớp: vận hành chọn lại buổi (app.reselect_enrollment_start)
// hoặc giữ ngày kèm ghi chú đã báo phụ huynh (app.confirm_schedule_off, ghi chú bắt buộc). Luật kiểm ở máy chủ; giao diện chỉ hiện lỗi có mã.
import { useState } from 'react';
import { errorOf } from '../../lib/db';
import { formatDate } from '../../lib/format';
import { Button } from '../../ui/Button';
import { FormDialog } from '../../ui/Dialogs';
import { TextAreaField, TextField } from '../../ui/Field';
import { Alert } from '../../ui/Feedback';
import { useToast } from '../../ui/toastContext';
import { scheduleOffReasonText } from './enrollLogic';
import { useConfirmScheduleOff, useReselectStart } from './useEnrollmentData';

type Which = 'reselect' | 'keep' | null;

export function ScheduleOffNotice({
  enrollmentId,
  startDate,
  reason,
  canEdit,
}: {
  enrollmentId: string;
  /** Ngày vào lớp hiện tại của dòng xếp lớp đang mở (YYYY-MM-DD). */
  startDate: string | null;
  reason: string | null;
  /** Có quyền Ghi danh · Sửa: không có thì chỉ đọc cảnh báo. */
  canEdit: boolean;
}) {
  const [which, setWhich] = useState<Which>(null);
  return (
    <>
      <Alert tone="warning" title="Lệch lịch">
        <p>
          Em chưa vào buổi nào của lớp và {scheduleOffReasonText(reason)}
          {startDate ? ` (ngày vào lớp ${formatDate(startDate)})` : ''}. Hệ thống không tự đổi ngày
          vào lớp.
        </p>
        {canEdit && (
          <div className="mt-2 flex flex-wrap gap-2">
            <Button variant="primary" onClick={() => setWhich('reselect')}>
              Chọn lại buổi vào lớp
            </Button>
            <Button variant="secondary" onClick={() => setWhich('keep')}>
              Giữ ngày
            </Button>
          </div>
        )}
      </Alert>
      {which === 'reselect' && (
        <ReselectDialog
          enrollmentId={enrollmentId}
          startDate={startDate}
          onClose={() => setWhich(null)}
        />
      )}
      {which === 'keep' && (
        <KeepDialog enrollmentId={enrollmentId} onClose={() => setWhich(null)} />
      )}
    </>
  );
}

function ReselectDialog({
  enrollmentId,
  startDate,
  onClose,
}: {
  enrollmentId: string;
  startDate: string | null;
  onClose: () => void;
}) {
  const toast = useToast();
  const reselect = useReselectStart(enrollmentId);
  const [date, setDate] = useState('');
  const [error, setError] = useState<string | null>(null);
  async function submit() {
    setError(null);
    try {
      await reselect.mutateAsync(date);
      toast({ tone: 'success', title: 'Đã chọn lại buổi vào lớp' });
      onClose();
    } catch (e) {
      setError(errorOf(e).message);
    }
  }
  return (
    <FormDialog
      open
      onOpenChange={(o) => !o && onClose()}
      title="Chọn lại buổi vào lớp"
      confirmLabel="Xác nhận"
      cancelLabel="Đóng"
      canSubmit={date !== ''}
      busy={reselect.isPending}
      error={error}
      onSubmit={() => void submit()}
    >
      <div className="flex flex-col gap-3">
        <p className="text-body">
          Chọn ngày của một buổi lớp còn hiệu lực làm ngày vào lớp mới. Chỉ chọn được ngày không sớm
          hơn ngày vào lớp hiện tại{startDate ? ` (${formatDate(startDate)})` : ''}; muốn vào sớm
          hơn thì xếp lại lớp qua ticket. Nên chọn buổi gần nhất sau ngày cũ.
        </p>
        <TextField
          label="Ngày vào lớp mới"
          required
          type="date"
          value={date}
          min={startDate ?? undefined}
          onChange={(e) => setDate(e.target.value)}
        />
      </div>
    </FormDialog>
  );
}

function KeepDialog({ enrollmentId, onClose }: { enrollmentId: string; onClose: () => void }) {
  const toast = useToast();
  const confirm = useConfirmScheduleOff(enrollmentId);
  const [note, setNote] = useState('');
  const [error, setError] = useState<string | null>(null);
  async function submit() {
    setError(null);
    try {
      await confirm.mutateAsync(note.trim());
      toast({ tone: 'success', title: 'Đã giữ ngày vào lớp' });
      onClose();
    } catch (e) {
      setError(errorOf(e).message);
    }
  }
  return (
    <FormDialog
      open
      onOpenChange={(o) => !o && onClose()}
      title="Giữ ngày vào lớp"
      confirmLabel="Giữ ngày"
      cancelLabel="Đóng"
      canSubmit={note.trim() !== ''}
      busy={confirm.isPending}
      error={error}
      onSubmit={() => void submit()}
    >
      <div className="flex flex-col gap-3">
        <p className="text-body">
          Giữ nguyên ngày vào lớp và ghi nhận đã báo phụ huynh. Cảnh báo sẽ được gỡ và không đặt lại
          cho dòng xếp lớp này.
        </p>
        <TextAreaField
          label="Ghi chú (đã báo phụ huynh thế nào)"
          required
          value={note}
          onChange={(e) => setNote(e.target.value)}
        />
      </div>
    </FormDialog>
  );
}
