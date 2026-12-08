// Ba ô ghi trên dòng của màn «Điểm danh»: «Vận hành» (bấm là tự lưu, không xoá về trống, R-DD-05), «Lý do liên hệ» và «Ghi chú»
// (R-DD-03, hai cột riêng; nút Lưu chỉ hiện khi đã sửa). Buổi đã Done thì khoá. Quyền và khoá do máy chủ quyết; ô chỉ hiện lỗi của hàm.
// app.set_attendance_ops chỉ đổi khoá được gửi. Hai ô Lý do, Ghi chú dùng chung nháp theo dòng: bấm Lưu ở ô nào cũng gửi mọi ô đang sửa của dòng
// (lý do «Khác» cần ghi chú lưu được cùng lúc, Ra soát RS-30-06).
import { errorOf } from '../../lib/db';
import { AttendanceStatusButtons, type AttendanceStatusOption } from '../../ui/AttendanceStatus';
import { Button } from '../../ui/Button';
import { Tag } from '../../ui/Data';
import { TextField } from '../../ui/Field';
import { OptionalSelect } from '../../ui/OptionalSelect';
import { useToast } from '../../ui/toastContext';
import type { BoardRow } from './attendanceTypes';
import { changedEntry, clearDraft, draftKey, setDraftField, useOpsDraft } from './opsDraft';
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
          <Tag tone="info">Hoàn thành · khoá</Tag>
        </span>
      )}
    </div>
  );
}

const readOnly = (row: BoardRow, canEdit: boolean) => !canEdit || row.locked;

/** Lưu mọi ô đang sửa của dòng trong một lần gọi (nháp chung, xem opsDraft.ts). */
function useSaveRowDraft(row: BoardRow) {
  const toast = useToast();
  const save = useSaveOpsEntry();
  const key = draftKey(row.session_id, row.student_id);
  const draft = useOpsDraft(key);
  const entry = changedEntry(draft, row);
  const run = () =>
    save.mutate(
      { sessionId: row.session_id, entry: { student_id: row.student_id, ...entry } },
      {
        onSuccess: () => {
          clearDraft(key);
          toast({ tone: 'success', title: 'Đã ghi liên hệ phụ huynh' });
        },
        onError: (e) => toast({ tone: 'danger', title: errorOf(e).message }),
      },
    );
  return { key, draft, entry, run, pending: save.isPending };
}

export function ReasonCell({
  row,
  reasons,
  canEdit,
}: {
  row: BoardRow;
  reasons: Option[];
  canEdit: boolean;
}) {
  const { key, draft, entry, run, pending } = useSaveRowDraft(row);
  if (readOnly(row, canEdit)) return <span>{row.contact_reason_name ?? '—'}</span>;
  const reason = draft.contact_reason_code ?? row.contact_reason_code ?? '';
  return (
    <div className="flex w-44 flex-col gap-1">
      <OptionalSelect
        label={`Lý do liên hệ ${row.student_name}`}
        value={reason}
        onChange={(v) => setDraftField(key, 'contact_reason_code', v)}
        options={reasons}
        placeholder="Chưa chọn"
      />
      {entry.contact_reason_code !== undefined && (
        <Button loading={pending} onClick={run}>
          {entry.note !== undefined ? 'Lưu cả ghi chú' : 'Lưu'}
        </Button>
      )}
    </div>
  );
}

export function NoteCell({ row, canEdit }: { row: BoardRow; canEdit: boolean }) {
  const { key, draft, entry, run, pending } = useSaveRowDraft(row);
  if (readOnly(row, canEdit)) return <span>{row.ops_note ?? '—'}</span>;
  const note = draft.note ?? row.ops_note ?? '';
  return (
    <div className="flex min-w-40 flex-col gap-1">
      <TextField
        label="Ghi chú"
        aria-label={`Ghi chú ${row.student_name}`}
        value={note}
        onChange={(e) => setDraftField(key, 'note', e.target.value)}
      />
      {entry.note !== undefined && (
        <Button loading={pending} onClick={run}>
          {entry.contact_reason_code !== undefined ? 'Lưu cả lý do' : 'Lưu'}
        </Button>
      )}
    </div>
  );
}
