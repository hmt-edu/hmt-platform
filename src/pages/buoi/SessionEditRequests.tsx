// Mục «Yêu cầu sửa» trên trang Buổi học (BUOI-02, C-30-15; R-GV-23, R-GIO-07): yêu cầu sửa sau Done giáo viên gửi qua ticket.
// Điểm danh: Quản lý cơ sở hoặc Admin bấm «Sửa điểm danh» (hộp BUOI-14, yêu cầu tự chuyển Đã sửa) hoặc «Từ chối» (bắt buộc lý do).
// Nhận xét: «Duyệt» mở cho giáo viên sửa một lần, hoặc «Từ chối»; TẠM chỉ Admin (chưa có vai quản lý đào tạo).
// Chưa có khung riêng trong canvas: bảng theo kiểu bảng Danh sách của chính trang này, hộp thoại dùng ConfirmDialog, FormDialog chung.
import { useState } from 'react';
import { errorOf } from '../../lib/db';
import { formatDateTime } from '../../lib/format';
import { FromLink } from '../../layout/FromLink';
import { Button } from '../../ui/Button';
import { Tag } from '../../ui/Data';
import { ConfirmDialog, FormDialog } from '../../ui/Dialogs';
import { TextAreaField } from '../../ui/Field';
import { Alert, Spinner } from '../../ui/Feedback';
import { useToast } from '../../ui/toastContext';
import {
  EDIT_STATUS_LABEL,
  EDIT_STATUS_TONE,
  EDIT_TARGET_LABEL,
  editActions,
  type EditPerms,
} from './editRequestLogic';
import type { RecordStudent } from './sessionTypes';
import { useDecideEditRequest, type SessionEditRequest } from './useSessionData';

const MUTED = <span className="text-fg-muted">—</span>;

export function SessionEditRequests({
  rows,
  loading,
  error,
  students,
  perms,
  onCorrect,
}: {
  rows: SessionEditRequest[];
  loading: boolean;
  error: string | null;
  students: RecordStudent[];
  perms: EditPerms;
  /** Mở hộp «Sửa điểm danh» chọn sẵn em của yêu cầu. */
  onCorrect: (studentId: string) => void;
}) {
  const toast = useToast();
  const decide = useDecideEditRequest();
  const [approving, setApproving] = useState<SessionEditRequest | null>(null);
  const [rejecting, setRejecting] = useState<SessionEditRequest | null>(null);
  const [note, setNote] = useState('');
  const [dialogError, setDialogError] = useState<string | null>(null);
  const nameOf = (id: string) => students.find((s) => s.student_id === id)?.full_name ?? '—';

  function closeDialogs() {
    setApproving(null);
    setRejecting(null);
    setNote('');
    setDialogError(null);
  }

  async function send(r: SessionEditRequest, approve: boolean) {
    setDialogError(null);
    try {
      await decide.mutateAsync({
        ticketId: r.ticket_id,
        approve,
        note: note.trim() === '' ? null : note.trim(),
      });
      toast({
        tone: 'success',
        title: approve ? 'Đã duyệt, giáo viên sửa được một lần' : 'Đã từ chối yêu cầu',
      });
      closeDialogs();
    } catch (e) {
      setDialogError(errorOf(e).message);
    }
  }

  return (
    <section className="mt-6 flex flex-col gap-2" aria-labelledby="buoi02-edit-requests">
      <h3
        id="buoi02-edit-requests"
        className="text-caption font-semibold tracking-wide text-fg-muted uppercase"
      >
        Yêu cầu sửa sau Hoàn thành
      </h3>
      {loading ? (
        <Spinner />
      ) : error ? (
        <Alert tone="danger">{error}</Alert>
      ) : rows.length === 0 ? (
        <p className="text-body text-fg-muted">
          Chưa có yêu cầu sửa nào. Giáo viên gửi yêu cầu bằng ticket giáo viên sau khi buổi Hoàn
          thành.
        </p>
      ) : (
        <div className="overflow-x-auto rounded-control border border-border">
          <table aria-label="Yêu cầu sửa sau Hoàn thành" className="w-full text-body">
            <thead className="bg-surface-subtle text-left text-caption text-fg-muted">
              <tr>
                <th className="px-3 py-2">Học sinh</th>
                <th className="px-3 py-2">Loại</th>
                <th className="px-3 py-2">Ticket</th>
                <th className="px-3 py-2">Gửi lúc</th>
                <th className="px-3 py-2">Tình trạng</th>
                <th className="px-3 py-2">Ghi chú người duyệt</th>
                <th className="px-3 py-2">
                  <span className="sr-only">Thao tác</span>
                </th>
              </tr>
            </thead>
            <tbody>
              {rows.map((r) => {
                const act = editActions(r, perms);
                return (
                  <tr key={r.ticket_id} className="border-t border-border">
                    <td className="px-3 py-2">{nameOf(r.student_id)}</td>
                    <td className="px-3 py-2">{EDIT_TARGET_LABEL[r.target]}</td>
                    <td className="px-3 py-2">
                      <FromLink className="text-link underline" to={`/crm/ticket/${r.ticket_id}`}>
                        {r.ticket_code}
                      </FromLink>
                    </td>
                    <td className="px-3 py-2">{formatDateTime(r.created_at)}</td>
                    <td className="px-3 py-2">
                      <Tag tone={EDIT_STATUS_TONE[r.status_code]}>
                        {EDIT_STATUS_LABEL[r.status_code]}
                      </Tag>
                    </td>
                    <td className="px-3 py-2">{r.decision_note ?? MUTED}</td>
                    <td className="px-3 py-2">
                      <span className="flex flex-wrap justify-end gap-2">
                        {act.correct && (
                          <Button size="sm" onClick={() => onCorrect(r.student_id)}>
                            Sửa điểm danh
                          </Button>
                        )}
                        {act.approve && (
                          <Button size="sm" variant="primary" onClick={() => setApproving(r)}>
                            Duyệt
                          </Button>
                        )}
                        {act.reject && (
                          <Button size="sm" onClick={() => setRejecting(r)}>
                            Từ chối
                          </Button>
                        )}
                      </span>
                    </td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        </div>
      )}
      <p className="text-caption text-fg-muted">
        Lý do giáo viên ghi nằm trong ticket. Sửa điểm danh: Quản lý cơ sở hoặc Admin sửa thẳng, yêu
        cầu tự chuyển Đã sửa. Sửa nhận xét: duyệt xong giáo viên sửa đúng em đó một lần.
      </p>

      <ConfirmDialog
        open={approving !== null}
        onOpenChange={(o) => !o && closeDialogs()}
        title="Duyệt yêu cầu sửa nhận xét?"
        summary={
          approving
            ? [
                { label: 'Học sinh', value: nameOf(approving.student_id) },
                { label: 'Ticket', value: approving.ticket_code },
              ]
            : undefined
        }
        note="Duyệt xong giáo viên sửa nhận xét của em này một lần; mỗi ô đổi ghi nhật ký."
        confirmLabel="Duyệt"
        cancelLabel="Để sau"
        busy={decide.isPending}
        error={dialogError}
        onConfirm={() => approving && void send(approving, true)}
      />
      <FormDialog
        open={rejecting !== null}
        onOpenChange={(o) => !o && closeDialogs()}
        title="Từ chối yêu cầu sửa"
        confirmLabel="Từ chối"
        tone="danger"
        cancelLabel="Đóng"
        canSubmit={note.trim() !== ''}
        busy={decide.isPending}
        error={dialogError}
        onSubmit={() => rejecting && void send(rejecting, false)}
      >
        <div className="flex flex-col gap-3">
          {rejecting && (
            <p className="text-body">
              {EDIT_TARGET_LABEL[rejecting.target]} · {nameOf(rejecting.student_id)} ·{' '}
              {rejecting.ticket_code}
            </p>
          )}
          <TextAreaField
            label="Lý do từ chối"
            required
            help="Giáo viên đọc được lý do này."
            value={note}
            onChange={(e) => setNote(e.target.value)}
          />
        </div>
      </FormDialog>
    </section>
  );
}
