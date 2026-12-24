// Gọi dữ liệu màn Phiếu nghiệp vụ: danh sách phân trang ở máy chủ (app.list_ticket_tasks), chi tiết một lần gọi (app.get_ticket_task),
// thao tác qua hàm nghiệp vụ (trình, duyệt, từ chối, thực hiện, huỷ). Luật chặn thật ở DB (migration 226).
import type { SupabaseClient } from '@supabase/supabase-js';
import { keepPreviousData, useQuery, useQueryClient } from '@tanstack/react-query';
import { useCallback } from 'react';
import { errorOf, rpc, useDb } from '../../lib/db';
import type { GroupCounts } from '../lead/leadTypes';
import { labelTaskGroups } from './phieuFilters';
import type { HoldTaskSummary } from './holdSummary';
import type { TaskFilters, TaskPage, TaskRecord } from './phieuTypes';

export function useTaskPage(filters: TaskFilters, offset: number, limit: number | null) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['task-list', filters, offset, limit],
    enabled: limit !== null,
    placeholderData: keepPreviousData,
    queryFn: () =>
      rpc<TaskPage>(supabase, 'list_ticket_tasks', {
        p_filters: filters,
        p_limit: limit,
        p_offset: offset,
      }),
  });
}

/** Số phiếu theo trường nhóm (Group By ở máy chủ, tối đa hai cấp): app.ticket_task_group_counts, bộ lọc giống list_ticket_tasks (mig 964). */
export function useTaskGroupCounts(filters: TaskFilters, fields: string[], enabled: boolean) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['task-groups', filters, fields],
    enabled: enabled && fields.length > 0,
    placeholderData: keepPreviousData,
    queryFn: async () =>
      labelTaskGroups(
        await rpc<GroupCounts>(supabase, 'ticket_task_group_counts', {
          p_filters: filters,
          p_fields: fields,
        }),
        fields,
      ),
  });
}

export function useTaskRecord(id: string | undefined) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['task-record', id],
    enabled: id !== undefined,
    queryFn: () => rpc<TaskRecord>(supabase, 'get_ticket_task', { p_id: id }),
  });
}

/** Danh mục lý do theo loại phiếu (giống hộp Tạo phiếu, mig 262, 427, 663). */
const TASK_REASON_CATALOG: Record<string, string> = {
  BAO_LUU: 'HOLD_REASON',
  CHUYEN_LOP: 'TRANSFER_REASON',
  DUNG_HOC: 'STOP_REASON',
};

export type TaskContext = {
  enrollmentCode: string | null;
  /** Lớp đang học (chưa thực hiện) hoặc lớp trước khi chuyển (phiếu Chuyển lớp đã thực hiện). */
  fromClass: string | null;
  toClass: string | null;
  reasonName: string | null;
};

type EnrollmentClassRow = {
  end_date: string | null;
  end_reason: string | null;
  start_date: string;
  class: { code: string } | null;
};

/**
 * Thông tin để người duyệt quyết (Soi UX CS-06): mã ghi danh, lớp hiện tại, lớp mới, tên lý do.
 * Ba câu đọc chạy song song, mỗi câu một dòng theo id (RLS của enrollment, class, catalog_item); phiếu không có ghi danh thì không gọi.
 */
export function useTaskContext(
  payload: { enrollment_id?: string; to_class_id?: string; reason_code?: string } | undefined,
  taskType: string | undefined,
  executed: boolean,
) {
  const supabase = useDb();
  const enrollmentId = payload?.enrollment_id ?? '';
  const toClassId = payload?.to_class_id ?? '';
  const reasonCode = payload?.reason_code ?? '';
  const catalog = taskType ? TASK_REASON_CATALOG[taskType] : undefined;
  return useQuery({
    queryKey: ['task-context', enrollmentId, toClassId, reasonCode, catalog, executed],
    enabled: enrollmentId !== '',
    staleTime: Infinity,
    queryFn: async (): Promise<TaskContext> => {
      const db = supabase.schema('app');
      const [enrollment, toClass, reason] = await Promise.all([
        db
          .from('enrollment')
          .select('code, enrollment_class(start_date, end_date, end_reason, class:class_id(code))')
          .eq('id', enrollmentId)
          .maybeSingle<{ code: string; enrollment_class: EnrollmentClassRow[] }>(),
        toClassId === ''
          ? Promise.resolve({ data: null, error: null })
          : db.from('class').select('code').eq('id', toClassId).maybeSingle<{ code: string }>(),
        reasonCode === '' || catalog === undefined
          ? Promise.resolve({ data: null, error: null })
          : db
              .from('catalog_item')
              .select('name')
              .eq('catalog_code', catalog)
              .eq('code', reasonCode)
              .maybeSingle<{ name: string }>(),
      ]);
      for (const r of [enrollment, toClass, reason]) if (r.error) throw errorOf(r.error);
      const rows = enrollment.data?.enrollment_class ?? [];
      const current = rows.find((r) => r.end_date === null) ?? null;
      // Chuyển lớp đã thực hiện: lớp cũ là dòng xếp lớp đóng gần nhất vì chuyển lớp.
      const previous =
        rows
          .filter((r) => r.end_reason === 'CHUYEN_LOP')
          .sort((a, b) => (a.start_date < b.start_date ? 1 : -1))[0] ?? null;
      const from = taskType === 'CHUYEN_LOP' && executed ? previous : current;
      return {
        enrollmentCode: enrollment.data?.code ?? null,
        fromClass: from?.class?.code ?? null,
        toClass: toClass.data?.code ?? null,
        reasonName: reason.data?.name ?? null,
      };
    },
  });
}

/** Buổi trong khoảng lùi ngày bắt đầu của phiếu Bảo lưu (968, Q-135): chỉ nêu cho người duyệt, không tự hoàn giờ. */
export type HoldBackdateSession = {
  session_id: string;
  session_date: string;
  class_code: string;
  session_no: number | null;
  deducted: boolean;
  teacher_status_name: string | null;
};

export function useHoldBackdateSessions(taskId: string | undefined, enabled: boolean) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['hold-backdate-sessions', taskId],
    enabled: enabled && taskId !== undefined,
    queryFn: () =>
      rpc<HoldBackdateSession[]>(supabase, 'hold_task_backdate_sessions', { p_task_id: taskId }),
  });
}

/** Tóm tắt phiếu Bảo lưu cho người duyệt (mig 1067, Soi UX CSKH dòng 30): ngày bắt đầu, ngày học lại, giờ còn giữ. */
export function useHoldTaskSummary(taskId: string | undefined, enabled: boolean) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['hold-task-summary', taskId],
    enabled: enabled && taskId !== undefined,
    queryFn: () => rpc<HoldTaskSummary>(supabase, 'hold_task_summary', { p_task_id: taskId }),
  });
}

export function useRefreshTasks() {
  const queryClient = useQueryClient();
  return useCallback(
    () =>
      Promise.all(
        ['task-list', 'task-record', 'task-groups'].map((key) =>
          queryClient.invalidateQueries({ queryKey: [key] }),
        ),
      ),
    [queryClient],
  );
}

export type TaskAction = 'submit' | 'approve' | 'reject' | 'execute' | 'cancel';

/** Một thao tác trên phiếu; `note` là ghi chú khi duyệt, lý do khi từ chối hoặc huỷ. */
export function runTaskAction(
  supabase: SupabaseClient,
  action: TaskAction,
  id: string,
  note?: string,
) {
  switch (action) {
    case 'submit':
      return rpc<null>(supabase, 'submit_ticket_task', { p_id: id });
    case 'approve':
      return rpc<null>(supabase, 'approve_ticket_task', { p_id: id, p_note: note ?? null });
    case 'reject':
      return rpc<null>(supabase, 'reject_ticket_task', { p_id: id, p_reason: note ?? '' });
    case 'execute':
      return rpc<null>(supabase, 'execute_ticket_task', { p_id: id });
    case 'cancel':
      return rpc<null>(supabase, 'cancel_ticket_task', { p_id: id, p_reason: note ?? '' });
  }
}
