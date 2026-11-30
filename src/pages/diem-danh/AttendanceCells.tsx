// Ba ô ghi trên dòng của màn «Điểm danh»: «Vận hành» (bấm là tự lưu, không xoá về trống, R-DD-05), «Lý do liên hệ» và «Ghi chú»
// (R-DD-03, hai cột riêng; nút Lưu chỉ hiện khi đã sửa). Buổi đã Done thì khoá. Quyền và khoá do máy chủ quyết; ô chỉ hiện lỗi của hàm.
// app.set_attendance_ops chỉ đổi khoá được gửi nên mỗi ô lưu riêng khoá của mình.
import { useState } from 'react';
import { errorOf } from '../../lib/db';
import { AttendanceStatusButtons, type AttendanceStatusOption } from '../../ui/AttendanceStatus';
import { Button } from '../../ui/Button';
import { Tag } from '../../ui/Data';
import { TextField } from '../../ui/Field';
import { OptionalSelect } from '../../ui/OptionalSelect';
import { useToast } from '../../ui/toastContext';
import type { BoardRow } from './attendanceTypes';
import { useSaveOpsEntry } from './useAttendanceData';

export type Option = AttendanceStatusOption;

export function OpsCell({
  row,
  statuses,
  canEdit,
}: {
  row: BoardRow;
  statuses: Option[];
  canEdit: boolean;
}) {
  const toast = useToast();
  const save = useSaveOpsEntry();
  return (
    <div className="flex flex-col gap-1">
      <AttendanceStatusButtons
        label={`Điểm danh ${row.student_name}`}
        statuses={statuses}
        value={row.ops_status_code}
        disabled={!canEdit || row.locked || save.isPending}
        onSelect={(code) => {
          if (row.ops_status_code === code) return;
          save.mutate(
            { sessionId: row.session_id, entry: { student_id: row.student_id, status_code: code } },
            { onError: (e) => toast({ tone: 'danger', title: errorOf(e).message }) },
          );
        }}
      />
      {row.locked && (
        <span>
          <Tag tone="info">Đã Done · khoá</Tag>
        </span>
      )}
    </div>
  );
}

const readOnly = (row: BoardRow, canEdit: boolean) => !canEdit || row.locked;

export function ReasonCell({
  row,
  reasons,
  canEdit,
}: {
  row: BoardRow;
  reasons: Option[];
  canEdit: boolean;
}) {
  const toast = useToast();
  const save = useSaveOpsEntry();
  const [reason, setReason] = useState(row.contact_reason_code ?? '');
  if (readOnly(row, canEdit)) return <span>{row.contact_reason_name ?? '—'}</span>;
  const changed = reason !== (row.contact_reason_code ?? '');
  return (
    <div className="flex w-44 flex-col gap-1">
      <OptionalSelect
        label={`Lý do liên hệ ${row.student_name}`}
        value={reason}
        onChange={setReason}
        options={reasons}
        placeholder="Chưa chọn"
      />
      {changed && (
        <Button
          loading={save.isPending}
          onClick={() =>
            save.mutate(
              {
                sessionId: row.session_id,
                entry: { student_id: row.student_id, contact_reason_code: reason },
              },
              {
                onSuccess: () => toast({ tone: 'success', title: 'Đã ghi liên hệ phụ huynh' }),
                onError: (e) => toast({ tone: 'danger', title: errorOf(e).message }),
              },
            )
          }
        >
          Lưu
        </Button>
      )}
    </div>
  );
}

export function NoteCell({ row, canEdit }: { row: BoardRow; canEdit: boolean }) {
  const toast = useToast();
  const save = useSaveOpsEntry();
  const [note, setNote] = useState(row.ops_note ?? '');
  if (readOnly(row, canEdit)) return <span>{row.ops_note ?? '—'}</span>;
  const changed = note !== (row.ops_note ?? '');
  return (
    <div className="flex min-w-40 flex-col gap-1">
      <TextField
        label="Ghi chú"
        aria-label={`Ghi chú ${row.student_name}`}
        value={note}
        onChange={(e) => setNote(e.target.value)}
      />
      {changed && (
        <Button
          loading={save.isPending}
          onClick={() =>
            save.mutate(
              {
                sessionId: row.session_id,
                entry: { student_id: row.student_id, note: note.trim() },
              },
              {
                onSuccess: () => toast({ tone: 'success', title: 'Đã ghi liên hệ phụ huynh' }),
                onError: (e) => toast({ tone: 'danger', title: errorOf(e).message }),
              },
            )
          }
        >
          Lưu
        </Button>
      )}
    </div>
  );
}
