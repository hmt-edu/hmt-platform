// Gọi dữ liệu màn «Điểm danh»: một rpc đọc (lọc, nhóm, phân trang ở máy chủ); ghi cột Vận hành từng dòng hoặc nhiều dòng.
import { keepPreviousData, useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { useCallback } from 'react';
import { rpc, useDb } from '../../lib/db';
import type { Board, BoardFilters } from './attendanceTypes';

export function useBoard(filters: BoardFilters, offset: number, limit: number | null) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['attendance-board', filters, offset, limit],
    enabled: limit !== null,
    placeholderData: keepPreviousData,
    retry: false,
    queryFn: () =>
      rpc<Board>(supabase, 'attendance_board', {
        p_filters: filters,
        p_limit: limit,
        p_offset: offset,
      }),
  });
}

function useRefreshAttendance() {
  const client = useQueryClient();
  return useCallback(async () => {
    await Promise.all(
      [
        'attendance-board',
        'session-record',
        'session-list',
        'session-pending',
        'session-done-info',
      ].map((key) => client.invalidateQueries({ queryKey: [key] })),
    );
  }, [client]);
}

type OpsEntry = {
  student_id: string;
  status_code?: string;
  contact_reason_code?: string;
  note?: string;
};

/** Ghi một dòng (app.set_attendance_ops): chỉ khoá được gửi mới đổi. */
export function useSaveOpsEntry() {
  const supabase = useDb();
  const refresh = useRefreshAttendance();
  return useMutation({
    mutationFn: (a: { sessionId: string; entry: OpsEntry }) =>
      rpc<number>(supabase, 'set_attendance_ops', {
        p_session_id: a.sessionId,
        p_entries: [a.entry],
      }),
    onSuccess: () => refresh(),
  });
}

/** Gán cùng lúc (app.set_attendance_ops_bulk): một giao dịch, một dòng bị chặn thì không ghi dòng nào. */
export function useBulkOps() {
  const supabase = useDb();
  const refresh = useRefreshAttendance();
  return useMutation({
    mutationFn: (entries: { session_id: string; student_id: string; status_code: string }[]) =>
      rpc<number>(supabase, 'set_attendance_ops_bulk', { p_entries: entries }),
    onSuccess: () => refresh(),
  });
}

type VisibleNote = { session_id: string; student_id: string; ops_visible_note: string };

/**
 * «Ghi chú gửi giáo viên» của các buổi đang hiện trên trang: một lần đọc, chỉ dòng có ghi chú (RLS lọc theo quyền Điểm danh · Xem).
 * Khoá của Map là `${session_id}:${student_id}`.
 */
export function useVisibleNotes(sessionIds: string[]) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['attendance-visible-notes', sessionIds],
    enabled: sessionIds.length > 0,
    // KHÔNG giữ dữ liệu của trang trước: em ở trang mới sẽ trông như chưa có ghi chú, gõ vào là đè mất chữ cũ.
    retry: false,
    queryFn: async () => {
      const { data, error } = await supabase
        .schema('app')
        .from('session_attendance')
        .select('session_id, student_id, ops_visible_note')
        .in('session_id', sessionIds)
        .eq('is_active', true)
        .not('ops_visible_note', 'is', null);
      if (error) throw error;
      return new Map(
        (data as VisibleNote[]).map((n) => [`${n.session_id}:${n.student_id}`, n.ops_visible_note]),
      );
    },
  });
}

/** Ghi «Ghi chú gửi giáo viên» một em (app.set_attendance_ops_visible_note); ghi chú rỗng là xoá. */
export function useSaveVisibleNote() {
  const supabase = useDb();
  const client = useQueryClient();
  return useMutation({
    mutationFn: (a: { sessionId: string; studentId: string; note: string }) =>
      rpc<number>(supabase, 'set_attendance_ops_visible_note', {
        p_session_id: a.sessionId,
        p_entries: [{ student_id: a.studentId, note: a.note }],
      }),
    onSuccess: () => client.invalidateQueries({ queryKey: ['attendance-visible-notes'] }),
  });
}
