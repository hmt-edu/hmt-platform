// Bản nháp điểm danh của giáo viên, dùng chung màn GV-05 và màn Buổi dạy: chọn trạng thái, hỏi lại khi đổi sang Vắng (R-V2-36),
// bấm Lưu mới ghi (QĐ-Đ18), hai người cùng sửa thì cho chọn bên được ghi (R-GV-09).
import { useMutation, useQueryClient } from '@tanstack/react-query';
import { useState } from 'react';
import { errorOf, rpc, useDb } from '../../lib/db';
import { useToast } from '../../ui/toastContext';
import { refreshSession } from './sessionCache';
import { isRetryableCode } from './useAutoSave';
import {
  buildEntries,
  clearAll,
  fillRemaining,
  needsAbsenceConfirm,
  setDraft,
  type AttendanceConflict,
  type AttendanceSheet,
  type AttendanceStudent,
  type Draft,
  type SaveResult,
} from './attendanceLogic';

export function useAttendanceDraft(sessionId: string, sheet: AttendanceSheet | undefined) {
  const supabase = useDb();
  const client = useQueryClient();
  const toast = useToast();
  const [draft, setDraftState] = useState<Draft>({});
  // Giờ ghi của từng ô lúc mở màn (hoặc sau lần lưu gần nhất): máy chủ so với giờ ghi hiện tại để phát hiện người khác vừa sửa.
  const [baseMarked, setBaseMarked] = useState<Record<string, string | null>>({});
  const [loadedFor, setLoadedFor] = useState<unknown>(null);
  const [absence, setAbsence] = useState<{ student: AttendanceStudent; code: string } | null>(null);
  const [conflicts, setConflicts] = useState<AttendanceConflict[] | null>(null);
  const [saveError, setSaveError] = useState<string | null>(null);

  // Nạp lại bảng (mở màn, sau khi lưu): lấy giờ ghi làm gốc so xung đột.
  if (sheet && loadedFor !== sheet) {
    setLoadedFor(sheet);
    setBaseMarked(
      Object.fromEntries(sheet.students.map((s) => [s.student_id, s.teacher_marked_at])),
    );
  }
  const students = sheet?.students ?? [];

  const mutation = useMutation({
    mutationFn: (entries: ReturnType<typeof buildEntries>) =>
      rpc<SaveResult>(supabase, 'save_attendance_teacher', {
        p_session_id: sessionId,
        p_entries: entries,
        // Mig 822: lưu điểm danh (tự lưu) không chốt buổi; chốt khi bấm «Tiếp: Nhận xét» (useCompleteSession).
        p_complete: false,
      }),
  });

  const reload = () => refreshSession(client, sessionId);

  /** Trả true khi đã ghi xong; false khi hỏng hoặc có ô xung đột. */
  // `sent`: bản nháp lúc gửi. Lưu xong chỉ bỏ các ô đã gửi mà chưa đổi tiếp: ô chọn thêm trong lúc đang lưu (tự lưu) vẫn giữ để lưu lần sau.
  async function send(
    entries: ReturnType<typeof buildEntries>,
    sent: Draft,
    quiet = false,
  ): Promise<boolean> {
    setSaveError(null);
    try {
      const result = await mutation.mutateAsync(entries);
      if (result.conflicts.length > 0) {
        setConflicts(result.conflicts);
        return false;
      }
      setConflicts(null);
      setDraftState((current) =>
        Object.fromEntries(
          Object.entries(current).filter(([k, v]) => !(k in sent) || sent[k] !== v),
        ),
      );
      await reload();
      if (!quiet) toast({ tone: 'success', title: 'Đã lưu điểm danh' });
      return true;
    } catch (e) {
      const { code, message } = errorOf(e);
      setSaveError(message);
      // Tự lưu gặp lỗi mạng: ném tiếp để tự lưu thử lại một lần (useAutoSave).
      if (quiet && isRetryableCode(code)) throw e;
      return false;
    }
  }

  return {
    draft,
    dirty: Object.keys(draft).length > 0,
    saving: mutation.isPending,
    saveError,
    absence,
    conflicts,
    choose(student: AttendanceStudent, code: string | null) {
      if (needsAbsenceConfirm(student, draft, code)) {
        setAbsence({ student, code: code ?? '' });
        return;
      }
      setDraftState((d) => setDraft(d, student, code));
    },
    /** Điền các em còn trống bằng một trạng thái («Cả lớp có mặt», R-GV-20); không đè ô đã chọn. */
    fillEmpty(code: string) {
      setDraftState((d) => fillRemaining(students, d, code));
    },
    /**
     * «↺ Làm lại» (artifact S05, Chat 02:56 15/12): xoá trạng thái, lý do và ghi chú của giáo viên cho cả buổi.
     * Trạng thái về «chưa điểm danh» qua bản nháp (tự lưu gửi mã rỗng, máy chủ xoá, mig 822);
     * ghi chú và lý do xoá bằng set_attendance_teacher_note với giá trị rỗng (mig 872, 904): xoá cùng lúc vì «Khác» không để trống ghi chú. Trả false khi xoá ghi chú lỗi.
     */
    async reset(): Promise<boolean> {
      setDraftState((d) => clearAll(students, d));
      const noted = students.filter((s) => s.teacher_note || s.teacher_reason_code);
      if (noted.length === 0) return true;
      try {
        await rpc<number>(supabase, 'set_attendance_teacher_note', {
          p_session_id: sessionId,
          p_entries: noted.map((s) => ({ student_id: s.student_id, note: '', reason_code: '' })),
        });
        await reload();
        return true;
      } catch (e) {
        toast({ tone: 'danger', title: errorOf(e).message });
        return false;
      }
    },
    /** quiet: tự lưu, không hiện thông báo «Đã lưu điểm danh». */
    save: (quiet = false) => send(buildEntries(students, draft, baseMarked), draft, quiet),
    confirmAbsence() {
      if (absence) setDraftState((d) => setDraft(d, absence.student, absence.code));
      setAbsence(null);
    },
    cancelAbsence: () => setAbsence(null),
    dismissConflicts: () => setConflicts(null),
    /** "Giữ của tôi": ghi đè, lấy giờ ghi hiện tại của ô vênh làm gốc. */
    async keepMine(list: AttendanceConflict[]) {
      const bases = {
        ...baseMarked,
        ...Object.fromEntries(list.map((c) => [c.student_id, c.marked_at])),
      };
      setBaseMarked(bases);
      await send(buildEntries(students, draft, bases), draft);
    },
    /** "Lấy của …": bỏ ô vênh khỏi bản nháp, ghi các ô còn lại. */
    async takeTheirs(list: AttendanceConflict[]) {
      const ids = new Set(list.map((c) => c.student_id));
      const rest: Draft = Object.fromEntries(Object.entries(draft).filter(([k]) => !ids.has(k)));
      setDraftState(rest);
      setConflicts(null);
      if (Object.keys(rest).length === 0) {
        await reload();
        return;
      }
      await send(buildEntries(students, rest, baseMarked), rest);
    },
  };
}

export type AttendanceDraft = ReturnType<typeof useAttendanceDraft>;
