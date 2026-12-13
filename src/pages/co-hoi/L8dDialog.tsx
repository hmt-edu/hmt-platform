// Hộp «Đã chốt – đơn trên Sheet» (L8D, mig 850): ngày chốt (bắt buộc) và ghi chú (tuỳ chọn). Khuôn FormDialog như hộp chuyển giai đoạn.
import { useState } from 'react';
import { errorOf } from '../../lib/db';
import { FormDialog } from '../../ui/Dialogs';
import { Alert } from '../../ui/Feedback';
import { TextAreaField } from '../../ui/Field';
import { DateInput } from '../../ui/Inputs';
import { dateToIso, isoToDate } from '../lead/leadRecord';
import { l8dDateError } from './oppL8d';

type Props = {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  /** "CO000124 · Anh Phạm Văn Tú". */
  subtitle: string;
  /** Hôm nay, yyyy-mm-dd (giờ Việt Nam). */
  today: string;
  /** Ngày chốt đã chọn trước đó (chọn lại thì sửa ngày). */
  initialClosedOn: string | null;
  onSubmit: (data: { closedOn: string; note: string | null }) => Promise<void>;
};

/** Mỗi lần mở là một biểu mẫu mới. */
export function L8dDialog(props: Props) {
  return props.open ? <L8dForm {...props} /> : null;
}

function L8dForm({ onOpenChange, subtitle, today, initialClosedOn, onSubmit }: Props) {
  const [closedOn, setClosedOn] = useState(initialClosedOn ?? '');
  const [note, setNote] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [touched, setTouched] = useState(false);

  const dateError = touched ? l8dDateError(closedOn, today) : null;

  async function submit() {
    setTouched(true);
    if (l8dDateError(closedOn, today) !== null) return;
    setBusy(true);
    setError(null);
    try {
      await onSubmit({ closedOn, note: note.trim() === '' ? null : note.trim() });
      onOpenChange(false);
    } catch (e) {
      setError(errorOf(e).message);
    } finally {
      setBusy(false);
    }
  }

  return (
    <FormDialog
      open
      onOpenChange={onOpenChange}
      title="Đã chốt – đơn trên Sheet"
      subtitle={subtitle}
      confirmLabel="Chọn L8D"
      canSubmit={closedOn !== ''}
      busy={busy}
      error={error}
      onSubmit={() => void submit()}
    >
      <div className="flex flex-col gap-4">
        <Alert tone="info">
          Dùng khi đơn hàng của cơ hội này đã lên ở Google Sheet, chưa lên trên hệ thống. Có đơn
          trên hệ thống thì nhóm con L8 tự đổi theo đơn.
        </Alert>
        <DateInput
          label="Ngày chốt"
          required
          value={isoToDate(closedOn)}
          onChange={(d) => setClosedOn(dateToIso(d))}
          error={dateError}
          max={isoToDate(today) ?? undefined}
        />
        <TextAreaField
          label="Ghi chú"
          value={note}
          onChange={(e) => setNote(e.target.value)}
          placeholder="Ví dụ: đơn ĐH tháng 12 ở Sheet cơ sở 4"
        />
      </div>
    </FormDialog>
  );
}
