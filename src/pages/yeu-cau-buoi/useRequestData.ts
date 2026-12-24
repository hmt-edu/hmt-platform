// Gọi dữ liệu yêu cầu buổi: một lần gọi cho danh sách (phân trang ở máy chủ), mỗi thao tác một hàm (R-BUOI-04). Luật do máy chủ quyết.
import { keepPreviousData, useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { useCallback } from 'react';
import { examRpcArgs, type ExamInput } from './examFields';
import { rpc, useDb } from '../../lib/db';
import type { GroupCounts } from '../lead/leadTypes';
import { labelRequestGroups, type RequestFilters } from './requestFilters';
import type { RequestPage } from './requestLogic';
import type { Planner } from './plannerLogic';

/** Một trang danh sách (mig 994: lọc, sắp xếp trong p_filters). `limit` null: đang Group By, không tải danh sách phẳng. */
export function useRequestPage(filters: RequestFilters, offset: number, limit: number | null) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['session-requests', filters, offset, limit],
    enabled: limit !== null,
    placeholderData: keepPreviousData,
    queryFn: () =>
      rpc<RequestPage>(supabase, 'list_session_requests', {
        p_filters: filters,
        p_limit: limit,
        p_offset: offset,
      }),
  });
}

/** Số yêu cầu theo nhóm (Group By ở máy chủ, mig 994). */
export function useRequestGroupCounts(filters: RequestFilters, fields: string[], enabled: boolean) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['session-requests', 'groups', filters, fields],
    enabled: enabled && fields.length > 0,
    placeholderData: keepPreviousData,
    queryFn: async () =>
      labelRequestGroups(
        await rpc<GroupCounts>(supabase, 'session_request_group_counts', {
          p_filters: filters,
          p_fields: fields,
        }),
        fields,
      ),
  });
}

function useRefreshRequests() {
  const queryClient = useQueryClient();
  return useCallback(
    () => queryClient.invalidateQueries({ queryKey: ['session-requests'] }),
    [queryClient],
  );
}

export type SaveArgs = {
  id: string | null;
  classId: string;
  date: string;
  start: string;
  end: string;
  roomId: string | null;
  note: string | null;
};

/** Lưu yêu cầu buổi củng cố ở Nháp rồi (tuỳ chọn) gửi duyệt; trả mã yêu cầu. */
export function useSaveRequest() {
  const supabase = useDb();
  const refresh = useRefreshRequests();
  return useMutation({
    mutationFn: async (a: SaveArgs & { submit: boolean; exam?: ExamInput | null }) => {
      const saved = await rpc<{ id: string; code: string }>(supabase, 'save_session_request', {
        p_id: a.id,
        p_class_id: a.classId,
        p_date: a.date,
        p_start: a.start,
        p_end: a.end,
        p_room_id: a.roomId,
        p_note: a.note,
      });
      // A25: loại Kiểm tra kèm cấu hình điểm, đặt khi yêu cầu còn Nháp (trước khi gửi duyệt).
      if (a.exam)
        await rpc<null>(supabase, 'set_request_exam', {
          p_request_id: saved.id,
          p_enabled: true,
          ...examRpcArgs(a.exam),
        });
      if (a.submit) await rpc<null>(supabase, 'submit_session_request', { p_id: saved.id });
      return saved;
    },
    onSuccess: () => refresh(),
  });
}

export function useApproveRequest() {
  const supabase = useDb();
  const refresh = useRefreshRequests();
  return useMutation({
    mutationFn: (id: string) =>
      rpc<{ session_id: string; warnings: string[] }>(supabase, 'approve_session_request', {
        p_id: id,
      }),
    onSuccess: () => refresh(),
  });
}

/** Kết quả kiểm trùng giờ trước khi duyệt (G21): trùng giáo viên thì chặn (08/12/2026); room_clash gồm câu chặn luật phòng (mig 1082) và câu nhắc sĩ số. */
export type RequestClash = {
  teacher_clash: string[];
  room_clash: string[];
  /** Mig 1093: câu chặn luật phòng (duyệt sẽ bị từ chối); câu nhắc sĩ số (không chặn). Thiếu thì coi như máy chủ cũ. */
  room_block?: string[];
  room_note?: string[];
};

export function useRequestClashCheck() {
  const supabase = useDb();
  return useMutation({
    mutationFn: (id: string) =>
      rpc<RequestClash>(supabase, 'session_request_clash_check', { p_id: id }),
  });
}

export function useRejectRequest() {
  const supabase = useDb();
  const refresh = useRefreshRequests();
  return useMutation({
    mutationFn: (a: { id: string; reason: string; note: string | null }) =>
      rpc<null>(supabase, 'reject_session_request', {
        p_id: a.id,
        p_reason_code: a.reason,
        p_note: a.note,
      }),
    onSuccess: () => refresh(),
  });
}

export function useCancelRequest() {
  const supabase = useDb();
  const refresh = useRefreshRequests();
  return useMutation({
    mutationFn: (id: string) => rpc<null>(supabase, 'cancel_session_request', { p_id: id }),
    onSuccess: () => refresh(),
  });
}

export type SupportArgs = {
  classId: string;
  studentIds: string[];
  date: string;
  start: string;
  end: string;
  teacherId: string;
  roomId: string | null;
  note: string | null;
};

/** Lưu yêu cầu học bổ trợ ở Nháp rồi (tuỳ chọn) gửi duyệt (app.save_support_request, R-BUOI-05); trả mã yêu cầu. */
export function useSaveSupport() {
  const supabase = useDb();
  const refresh = useRefreshRequests();
  return useMutation({
    mutationFn: async (a: SupportArgs & { submit: boolean; exam?: ExamInput | null }) => {
      const saved = await rpc<{ id: string; code: string }>(supabase, 'save_support_request', {
        p_id: null,
        p_class_id: a.classId,
        p_student_ids: a.studentIds,
        p_date: a.date,
        p_start: a.start,
        p_end: a.end,
        p_teacher_id: a.teacherId,
        p_room_id: a.roomId,
        p_note: a.note,
      });
      // A25: loại Kiểm tra kèm cấu hình điểm, đặt khi yêu cầu còn Nháp (trước khi gửi duyệt).
      if (a.exam)
        await rpc<null>(supabase, 'set_request_exam', {
          p_request_id: saved.id,
          p_enabled: true,
          ...examRpcArgs(a.exam),
        });
      if (a.submit) await rpc<null>(supabase, 'submit_session_request', { p_id: saved.id });
      return saved;
    },
    onSuccess: () => refresh(),
  });
}

export type MakeupArgs = {
  classId: string;
  studentIds: string[];
  date: string;
  start: string;
  end: string;
  teacherId: string | null;
  roomId: string | null;
  reason: string;
};

/** Lưu yêu cầu học bù ở Nháp rồi (tuỳ chọn) gửi duyệt (app.save_makeup_request, R-BUOI-03); trả mã yêu cầu. */
export function useSaveMakeup() {
  const supabase = useDb();
  const refresh = useRefreshRequests();
  return useMutation({
    mutationFn: async (a: MakeupArgs & { submit: boolean; exam?: ExamInput | null }) => {
      const saved = await rpc<{ id: string; code: string }>(supabase, 'save_makeup_request', {
        p_id: null,
        p_class_id: a.classId,
        p_student_ids: a.studentIds,
        p_date: a.date,
        p_start: a.start,
        p_end: a.end,
        p_teacher_id: a.teacherId,
        p_room_id: a.roomId,
        p_reason: a.reason,
      });
      // A25: loại Kiểm tra kèm cấu hình điểm, đặt khi yêu cầu còn Nháp (trước khi gửi duyệt).
      if (a.exam)
        await rpc<null>(supabase, 'set_request_exam', {
          p_request_id: saved.id,
          p_enabled: true,
          ...examRpcArgs(a.exam),
        });
      if (a.submit) await rpc<null>(supabase, 'submit_session_request', { p_id: saved.id });
      return saved;
    },
    onSuccess: () => refresh(),
  });
}

/** Lịch lớp trong tháng, trùng giờ giáo viên ở giờ đang chọn, gợi ý khung trống (mig 1056). Một lần gọi, chỉ đọc. */
export function useRequestPlanner(args: {
  classId: string;
  month: string;
  teacherId: string | null;
  date: string | null;
  start: string | null;
  end: string | null;
}) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['session-request-planner', args],
    enabled: args.classId !== '',
    placeholderData: keepPreviousData,
    queryFn: () =>
      rpc<Planner>(supabase, 'session_request_planner', {
        p_class_id: args.classId,
        p_month: args.month,
        p_teacher_id: args.teacherId,
        p_date: args.date,
        p_start: args.start,
        p_end: args.end,
      }),
  });
}

/** YC-03 (Soi UX dòng 121): buổi vắng gần nhất của từng em, hiện cạnh tên ở biểu mẫu học bù. Một lần gọi cho cả lớp. */
export function useClassLastAbsences(classId: string) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['class-last-absences', classId],
    queryFn: () =>
      rpc<{ student_id: string; session_date: string }[]>(supabase, 'class_last_absences', {
        p_class_id: classId,
      }),
  });
}
