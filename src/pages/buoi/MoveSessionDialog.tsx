// BUOI-05 Dời một buổi (hộp thoại K08): đổi ngày, giờ, phòng; kiểm luật phòng học (mig 1082) và trùng giờ giáo viên (R-LOP-08) trước khi lưu.
// Chỉ đổi cho buổi này, giáo viên và thời khoá biểu của lớp không đổi. Luật (buổi chưa Done, giờ hợp lệ) do máy chủ quyết.
import { useState } from 'react';
import { errorOf } from '../../lib/db';
import { FormDialog } from '../../ui/Dialogs';
import { Alert } from '../../ui/Feedback';
import { TextAreaField, TextField } from '../../ui/Field';
import { OptionalSelect } from '../../ui/OptionalSelect';
import { useToast } from '../../ui/toastContext';
import { canSubmitMove, moveArgsOf, moveBeforeStartNotice } from './sessionLogic';
import type { SessionRecord } from './sessionTypes';
import { useMoveCheck, useMoveOptions, useMoveSession } from './useSessionData';

export function MoveSessionDialog({
  session,
  open,
  onClose,
}: {
  session: SessionRecord['session'];
  open: boolean;
  onClose: () => void;
}) {
  return open ? <Body session={session} onClose={onClose} /> : null;
}

function Body({ session, onClose }: { session: SessionRecord['session']; onClose: () => void }) {
  const toast = useToast();
  const options = useMoveOptions(session.id, true);
  const move = useMoveSession(session.id);
  const [date, setDate] = useState(session.session_date);
  const [start, setStart] = useState(session.start_time);
  const [end, setEnd] = useState(session.end_time);
  const [room, setRoom] = useState<string | null>(null);
  // Mig 1033 (Soi UX Đào tạo dòng 115): lý do dời, không bắt buộc; có thì ghi vào nhật ký buổi.
  const [reason, setReason] = useState('');
  const [error, setError] = useState<string | null>(null);
  const roomId = room ?? options.data?.current_room_id ?? null;
  const args = moveArgsOf(date, start, end, roomId);
  const check = useMoveCheck(session.id, args);
  // R-LOP-08 (08/12/2026): trùng giờ giáo viên, trợ giảng bị CHẶN (máy chủ chặn, ở đây khoá nút sớm).
  // Mig 1082 (Q-176): room_clash gồm câu chặn của luật phòng (máy chủ từ chối khi lưu) và câu nhắc sĩ số vượt số chỗ (không chặn).
  // Máy chủ chưa có mig 1093 (thiếu room_block) thì giữ cách cũ: mọi câu về phòng hiện vàng, không khoá nút.
  const roomBlocks = check.data?.room_block ?? [];
  const roomNotes =
    check.data?.room_note ?? (check.data?.room_block ? [] : (check.data?.room_clash ?? []));
  const teacherClashes = check.data?.teacher_clash ?? [];
  // Mig 944: ngày đã qua bị chặn (khoá nút sớm); trước ngày khai giảng chỉ cảnh báo.
  const pastDate = check.data?.past_date === true;
  // Soi UX dòng 149: ngày đã qua thì chỉ hiện câu chặn, không kèm câu «vẫn lưu được».
  const beforeStartNotice = moveBeforeStartNotice(pastDate, check.data?.before_start ?? null);
  // Không đổi gì thì không cho Xác nhận (Soi UX BUOI-05: trước đây vẫn báo «Đã dời buổi»).
  const unchanged =
    date === session.session_date &&
    start === session.start_time &&
    end === session.end_time &&
    room === null;

  async function submit() {
    if (!args) return;
    setError(null);
    try {
      await move.mutateAsync({ ...args, reason });
      toast({ tone: 'success', title: 'Đã dời buổi' });
      onClose();
    } catch (e) {
      setError(errorOf(e).message);
    }
  }

  return (
    <FormDialog
      open
      onOpenChange={(o) => !o && onClose()}
      title="Dời buổi"
      subtitle={`${session.class_code} · Buổi ${session.session_no ?? '—'}`}
      confirmLabel="Xác nhận"
      cancelLabel="Đóng"
      canSubmit={canSubmitMove({
        validArgs: args !== null,
        teacherClashes: teacherClashes.length,
        roomBlocks: roomBlocks.length,
        pastDate,
        unchanged,
      })}
      busy={move.isPending}
      error={error}
      onSubmit={() => void submit()}
    >
      <div className="flex flex-col gap-3">
        <TextField
          label="Ngày mới"
          type="date"
          required
          value={date}
          onChange={(e) => setDate(e.target.value)}
        />
        <div className="grid grid-cols-2 gap-3">
          <TextField
            label="Giờ bắt đầu"
            type="time"
            required
            value={start}
            onChange={(e) => setStart(e.target.value)}
          />
          <TextField
            label="Giờ kết thúc"
            type="time"
            required
            value={end}
            onChange={(e) => setEnd(e.target.value)}
          />
        </div>
        <OptionalSelect
          label="Phòng"
          value={roomId ?? ''}
          onChange={(v) => setRoom(v === '' ? null : v)}
          options={(options.data?.rooms ?? []).map((r) => ({ value: r.id, label: r.code }))}
          placeholder="Giữ phòng hiện tại"
        />
        <TextAreaField
          label="Lý do dời"
          value={reason}
          onChange={(e) => setReason(e.target.value)}
          help="Không bắt buộc. Có lý do thì ghi vào nhật ký của buổi."
        />
        <div aria-live="polite" className="flex flex-col gap-2">
          {teacherClashes.map((c) => (
            <Alert key={c} tone="danger">
              {c}. Không dời được vào giờ này: chọn ngày hoặc giờ khác.
            </Alert>
          ))}
          {pastDate && (
            <Alert tone="danger">
              Không dời buổi sang ngày đã qua. Chọn ngày từ hôm nay trở đi.
            </Alert>
          )}
          {beforeStartNotice && <Alert tone="warning">{beforeStartNotice}</Alert>}
          {roomBlocks.map((c) => (
            <Alert key={c} tone="danger">
              {c}
            </Alert>
          ))}
          {roomNotes.map((c) => (
            <Alert key={c} tone="warning">
              {c}
            </Alert>
          ))}
        </div>
        <p className="text-caption text-fg-muted">
          Chỉ đổi cho buổi này, giáo viên và thời khoá biểu của lớp không đổi. Muốn đổi cho cả lớp,
          sửa thời khoá biểu ở bản ghi lớp.
        </p>
      </div>
    </FormDialog>
  );
}
