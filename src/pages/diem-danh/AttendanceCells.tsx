// Các ô ghi trên dòng của màn «Điểm danh»: «Vận hành» (bấm là tự lưu; bấm lại ô đang chọn thì xoá về trống khi buổi chưa Done, Chat chốt 22/12
// dòng 106; buổi Done khoá), «Lý do liên hệ» và «Ghi chú»
// (R-DD-03, hai cột riêng; nút Lưu chỉ hiện khi đã sửa). Buổi đã Done thì khoá. Quyền và khoá do máy chủ quyết; ô chỉ hiện lỗi của hàm.
// app.set_attendance_ops chỉ đổi khoá được gửi. Hai ô Lý do, Ghi chú dùng chung nháp theo dòng: bấm Lưu ở ô nào cũng gửi mọi ô đang sửa của dòng
// (lý do «Khác» cần ghi chú lưu được cùng lúc, Ra soát RS-30-06).
import { useState } from 'react';
import { errorOf } from '../../lib/db';
import { AttendanceStatusButtons, type AttendanceStatusOption } from '../../ui/AttendanceStatus';
import { Button } from '../../ui/Button';
import { Tag } from '../../ui/Data';
import { INPUT_CELL_CLASS } from '../../ui/Field';
import { cn } from '../../ui/cn';
import { OptionalSelect } from '../../ui/OptionalSelect';
import { useToast } from '../../ui/toastContext';
import type { BoardRow } from './attendanceTypes';
import { opsSavedToast } from './opsSavedToast';
import { changedEntry, clearDraft, draftKey, setDraftField, useOpsDraft } from './opsDraft';
import { nextOpsStatus } from './attendanceLogic';
import { useSaveOpsEntry, useSaveVisibleNote } from './useAttendanceData';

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
          const scope = `diem-danh-${row.session_id}-${row.student_id}`;
          const send = (next: string, previous: string | null) =>
            save.mutate(
              {
                sessionId: row.session_id,
                entry: { student_id: row.student_id, status_code: next },
              },
              {
                // Soi UX Đào tạo dòng 64: lưu xong báo ngắn, có Hoàn tác (đặt lại trạng thái cũ). Lỗi thì toast đỏ
                // không tự tắt (Toast giữ tone danger), nút vẫn theo trạng thái máy chủ.
                onSuccess: () => {
                  const saved = opsSavedToast(row.student_name, next, previous, statuses);
                  toast({
                    scope,
                    title: saved.title,
                    action: { label: 'Hoàn tác', onClick: () => send(saved.undoCode, next) },
                  });
                },
                onError: (e) => toast({ scope, tone: 'danger', title: errorOf(e).message }),
              },
            );
          send(nextOpsStatus(row.ops_status_code, code), row.ops_status_code);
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
    <div className="flex w-full flex-col gap-1 sm:w-44">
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

// Chat 17:45 (Soi UX Đào tạo 61): ô rộng theo thẻ trên điện thoại (không lố mép thẻ); từ 640px giữ bề rộng cố định của cột.
export function NoteCell({ row, canEdit }: { row: BoardRow; canEdit: boolean }) {
  const { key, draft, entry, run, pending } = useSaveRowDraft(row);
  if (readOnly(row, canEdit)) return <span>{row.ops_note ?? '—'}</span>;
  const note = draft.note ?? row.ops_note ?? '';
  return (
    // Không có chữ «Ghi chú» trên ô (tiêu đề cột đã nói, anh Trường 24/12): ô thẳng hàng với ô «Lý do liên hệ», dòng thấp lại.
    <div className="flex w-full flex-col gap-1 sm:w-48">
      <input
        aria-label={`Ghi chú ${row.student_name}`}
        className={cn(INPUT_CELL_CLASS, 'w-full')}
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

/** «Ghi chú gửi GV» (mig 872): giáo viên đọc ở bước Điểm danh. Bấm vào mới hiện ô gõ; buổi Hoàn thành hoặc không có quyền Sửa thì chỉ xem. */
export function VisibleNoteCell({ row, canEdit }: { row: BoardRow; canEdit: boolean }) {
  const toast = useToast();
  const save = useSaveVisibleNote();
  const [draft, setDraft] = useState<{ key: string; text: string } | null>(null);
  const saved = row.ops_visible_note;
  if (saved === undefined) return <span className="text-fg-muted">…</span>;
  const key = draftKey(row.session_id, row.student_id);
  // Nháp gắn với dòng: bảng đổi trang mà dùng lại ô này thì không mang chữ của em trước sang em sau.
  const text = draft?.key === key ? draft.text : null;
  const shown = saved && (
    <span className="block max-w-full truncate sm:max-w-48" title={saved}>
      {saved}
    </span>
  );
  if (readOnly(row, canEdit)) return shown || <span>—</span>;
  if (text === null)
    return (
      <button
        type="button"
        aria-label={`Sửa ghi chú gửi giáo viên ${row.student_name}`}
        className="focus-ring min-h-8 rounded-control px-1 text-left hover:bg-hover"
        onClick={() => setDraft({ key, text: saved ?? '' })}
      >
        {shown || <span className="text-link">Thêm</span>}
      </button>
    );
  const run = () =>
    save.mutate(
      { sessionId: row.session_id, studentId: row.student_id, note: text.trim() },
      {
        onSuccess: () => {
          setDraft(null);
          toast({ tone: 'success', title: 'Đã lưu ghi chú gửi giáo viên' });
        },
        onError: (e) => toast({ tone: 'danger', title: errorOf(e).message }),
      },
    );
  return (
    // Cùng kiểu ô Ghi chú: không chữ trên ô, tên đọc được nằm ở aria-label.
    <div className="flex w-full flex-col gap-1 sm:w-48">
      <input
        aria-label={`Ghi chú gửi giáo viên ${row.student_name}`}
        className={cn(INPUT_CELL_CLASS, 'w-full')}
        autoFocus
        maxLength={500} // allow-number: khớp giới hạn của hàm DB set_attendance_ops_visible_note
        value={text}
        onChange={(e) => setDraft({ key, text: e.target.value })}
      />
      <div className="flex gap-1">
        <Button loading={save.isPending} onClick={run}>
          Lưu
        </Button>
        <Button variant="ghost" disabled={save.isPending} onClick={() => setDraft(null)}>
          Huỷ
        </Button>
      </div>
    </div>
  );
}
