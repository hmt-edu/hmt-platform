// Cột «Ghi chú» của giáo viên ở bước Điểm danh (S05): chọn lý do cho em Đi muộn hoặc Vắng (R-DD-08, mig 904) và ghi chú từng em (R-DD-05, mig 872).
// Chọn lý do là lưu ngay; ô chữ lưu khi rời ô. Lý do không bắt buộc; mục cần ghi chú («Khác») thì chờ có ghi chú mới gửi. Em Có mặt hoặc chưa
// điểm danh chỉ có ô ghi chú như trước. Luật do máy chủ kiểm (app.set_attendance_teacher_note).
import { useQueryClient } from '@tanstack/react-query';
import { useId, useRef, useState } from 'react';
import { errorOf, rpc, useDb } from '../../lib/db';
import { INPUT_CLASS } from '../../ui/Field';
import { OptionalSelect } from '../../ui/OptionalSelect';
import { useToast } from '../../ui/toastContext';
import { allowsReason, type AttendanceReason, type AttendanceStudent } from './attendanceLogic';
import { refreshSession } from './sessionCache';

export function TeacherReasonCell({
  sessionId,
  student,
  status,
  reasons,
  disabled,
  beforeSave,
}: {
  sessionId: string;
  student: AttendanceStudent;
  /** Trạng thái đang hiện (kể cả chưa lưu xong). */
  status: string | null;
  reasons: AttendanceReason[];
  disabled: boolean;
  /** Lưu xong trạng thái đang chờ rồi mới ghi lý do: máy chủ kiểm lý do theo trạng thái đã lưu. Trả false khi chưa lưu được. */
  beforeSave: () => Promise<boolean>;
}) {
  const supabase = useDb();
  const client = useQueryClient();
  const toast = useToast();
  const hintId = useId();
  // Lý do vừa chọn mà máy chủ chưa giữ (đang lưu, hoặc «Khác» đang chờ ghi chú); undefined = theo bản máy chủ.
  const [picked, setPicked] = useState<string | undefined>(undefined);
  const savedNote = student.teacher_note ?? '';
  // Ô ghi chú đang trống trên màn (không phải bản máy chủ: ghi chú có thể đang lưu dở).
  const [blankNote, setBlankNote] = useState(savedNote === '');
  const noteRef = useRef<HTMLInputElement>(null);
  // Các lần lưu của một em đi lần lượt: hai lần gọi cùng lúc có thể tới máy chủ ngược thứ tự, bản cũ đè bản mới.
  const queue = useRef<Promise<void>>(Promise.resolve());
  const savedReason = student.teacher_reason_code ?? '';
  const open = reasons.length > 0 && allowsReason(status);
  const reason = open ? (picked ?? savedReason) : '';
  const needsNote = reasons.some((r) => r.code === reason && r.requires_note);
  const waitingNote = needsNote && blankNote;

  function save(entry: { note?: string; reason_code?: string }) {
    queue.current = queue.current.then(() => send(entry));
  }

  async function send(entry: { note?: string; reason_code?: string }) {
    try {
      if (!(await beforeSave())) return;
      await rpc<number>(supabase, 'set_attendance_teacher_note', {
        p_session_id: sessionId,
        p_entries: [{ student_id: student.student_id, ...entry }],
      });
      await refreshSession(client, sessionId);
    } catch (e) {
      toast({ tone: 'danger', title: errorOf(e).message });
    } finally {
      // Chỉ bỏ lựa chọn vừa gửi: trong lúc lưu có thể đã chọn mục khác («Khác» đang chờ ghi chú).
      setPicked((now) => (now === entry.reason_code ? undefined : now));
    }
  }

  function pick(code: string) {
    if (code === reason) return;
    setPicked(code);
    const note = noteRef.current?.value.trim() ?? '';
    setBlankNote(note === '');
    // Mục cần ghi chú mà ô trống thì chờ. Còn lại gửi ngay, kèm chữ trong ô nếu khác bản máy chủ: chữ đó có thể đang lưu dở,
    // hoặc vừa xoá trắng khi còn là «Khác» nên chưa gửi được.
    if (note === '' && reasons.some((r) => r.code === code && r.requires_note)) return;
    save(note === savedNote.trim() ? { reason_code: code } : { note, reason_code: code });
  }

  function leaveNote(value: string) {
    const note = value.trim();
    // Mục cần ghi chú mà ô trống: không gửi, câu nhắc dưới ô nói phải ghi gì.
    if (needsNote && note === '') return;
    if (note === savedNote.trim() && reason === savedReason) return;
    // Chỉ gửi kèm lý do khi đang chờ ghi chú («Khác» vừa chọn): gửi thừa thì có thể đè lý do vừa chọn ở lần lưu ngay sau.
    save(reason !== savedReason && open ? { note, reason_code: reason } : { note });
  }

  // Mục đã Ngừng không còn trong danh sách chọn nhưng dòng cũ vẫn phải hiện đúng tên.
  const options = reasons.map((r) => ({ value: r.code, label: r.name }));
  if (savedReason !== '' && !reasons.some((r) => r.code === savedReason))
    options.push({ value: savedReason, label: student.teacher_reason_name ?? savedReason });

  return (
    // Phím trong ô chọn và ô chữ không phải phím tắt 1–4, mũi tên của hàng (danh sách xổ xuống nổi bọt sự kiện lên hàng).
    <div className="flex min-w-0 flex-col gap-1" onKeyDown={(e) => e.stopPropagation()}>
      {open && (
        <OptionalSelect
          label={`Lý do của ${student.full_name}`}
          value={reason}
          onChange={pick}
          options={options}
          placeholder="Chọn lý do"
          disabled={disabled}
        />
      )}
      {/* Ô ghi chú luôn hiện: lý do không bắt buộc nên em Vắng chưa chọn lý do vẫn ghi chú được (Tester 17:40 20/12). */}
      <input
        ref={noteRef}
        key={savedNote}
        aria-label={`Ghi chú của ${student.full_name}`}
        aria-describedby={waitingNote ? hintId : undefined}
        aria-required={needsNote || undefined}
        className={INPUT_CLASS}
        defaultValue={savedNote}
        maxLength={500} // allow-number: khớp giới hạn của hàm DB set_attendance_teacher_note
        placeholder="Ghi chú"
        disabled={disabled}
        onChange={(event) => setBlankNote(event.target.value.trim() === '')}
        onBlur={(event) => leaveNote(event.target.value)}
      />
      {waitingNote && (
        <p id={hintId} className="text-caption text-on-warning-subtle">
          Cần ghi chú để lưu lý do này
        </p>
      )}
    </div>
  );
}
