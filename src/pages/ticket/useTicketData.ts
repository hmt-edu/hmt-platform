// Gọi dữ liệu màn Ticket: danh sách phân trang ở máy chủ (app.list_tickets), một lần gọi mỗi trang.
import { keepPreviousData, useQuery, useQueryClient } from '@tanstack/react-query';
import type { SupabaseClient } from '@supabase/supabase-js';
import { useCallback } from 'react';
import { errorOf, HmtError, rpc, useDb } from '../../lib/db';
import type { GroupCounts } from '../lead/leadTypes';
import type { TicketBoardColumn, TicketFilters, TicketPage, TicketRecord } from './ticketTypes';

export function useTicketPage(
  filters: TicketFilters,
  offset: number,
  limit: number | null,
  enabled = true,
) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['ticket-list', filters, offset, limit],
    enabled: enabled && limit !== null,
    placeholderData: keepPreviousData,
    queryFn: () =>
      rpc<TicketPage>(supabase, 'list_tickets', {
        p_filters: filters,
        p_limit: limit,
        p_offset: offset,
      }),
  });
}

/** Số ticket theo trường nhóm (Group By ở máy chủ, tối đa hai cấp): app.ticket_group_counts, bộ lọc giống list_tickets. */
export function useTicketGroupCounts(filters: TicketFilters, fields: string[], enabled: boolean) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['ticket-groups', filters, fields],
    enabled: enabled && fields.length > 0,
    placeholderData: keepPreviousData,
    queryFn: () =>
      rpc<GroupCounts>(supabase, 'ticket_group_counts', { p_filters: filters, p_fields: fields }),
  });
}

export function useRefreshTickets() {
  const queryClient = useQueryClient();
  return useCallback(
    () =>
      Promise.all(
        ['ticket-list', 'ticket-board', 'ticket-groups'].map((key) =>
          queryClient.invalidateQueries({ queryKey: [key] }),
        ),
      ),
    [queryClient],
  );
}

/** Kanban CSN-02: một lần gọi app.ticket_board cho cả bảy cột trạng thái; chỉ gọi khi đang xem Kanban. */
export function useTicketBoard(filters: TicketFilters, perColumn: number | null, enabled: boolean) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['ticket-board', filters, perColumn],
    enabled: enabled && perColumn !== null,
    placeholderData: keepPreviousData,
    queryFn: () =>
      rpc<TicketBoardColumn[]>(supabase, 'ticket_board', {
        p_filters: filters,
        p_per_column: perColumn,
      }),
  });
}

/** CSN-03: chi tiết một ticket và dòng thời gian, một lần gọi app.get_ticket. */
/** Địa chỉ /crm/ticket/<id> phải là uuid; gõ mã ticket (DN-…) hay đường dẫn sai thì báo không tìm thấy, không bảo «kiểm tra mạng» (Soi UX CSKH dòng 45), như Đơn hàng. */
const TICKET_ID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
export const isTicketId = (id: string): boolean => TICKET_ID_PATTERN.test(id);
const NOT_FOUND = 'Không tìm thấy ticket. Mở ticket từ danh sách Tất cả ticket.';

export function useTicketRecord(id: string | undefined) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['ticket-record', id],
    enabled: id !== undefined,
    // Không tìm thấy thì không thử lại (thử lại không đổi được kết quả); lỗi khác vẫn thử lại như mặc định.
    retry: (count, error) => errorOf(error).code !== 'HMT_KHONG_TIM_THAY' && count < 3, // allow-number: số lần thử lại mặc định của react-query
    queryFn: async () => {
      if (id === undefined || !isTicketId(id)) throw new HmtError('HMT_KHONG_TIM_THAY', NOT_FOUND);
      const row = await rpc<TicketRecord | null>(supabase, 'get_ticket', { p_id: id });
      if (!row) throw new HmtError('HMT_KHONG_TIM_THAY', NOT_FOUND);
      return row;
    },
  });
}

/** Thêm ghi chú vào dòng thời gian (app.add_ticket_note). */
export function addTicketNote(supabase: SupabaseClient, id: string, note: string) {
  return rpc<null>(supabase, 'add_ticket_note', { p_id: id, p_note: note });
}

/** Đổi trạng thái theo luồng chung (app.change_ticket_status); luật chặn trả lỗi HMT_* tiếng Việt. */
export function changeTicketStatus(
  supabase: SupabaseClient,
  args: { id: string; to: string; note?: string; satisfaction?: number; resolution?: string },
) {
  return rpc<null>(supabase, 'change_ticket_status', {
    p_id: args.id,
    p_to: args.to,
    p_note: args.note ?? null,
    p_satisfaction: args.satisfaction ?? null,
    p_resolution: args.resolution ?? null,
  });
}

/** Nâng cấp khiếu nại thêm một mức: Quản lý cơ sở rồi Ban giám đốc, lý do bắt buộc (app.escalate_ticket, migration 425). */
export function escalateTicket(supabase: SupabaseClient, args: { id: string; reason: string }) {
  return rpc<string>(supabase, 'escalate_ticket', { p_id: args.id, p_reason: args.reason });
}

/** Nhân viên nhận giao ticket của một cơ sở (app.list_ticket_assignees); chỉ gọi khi mở hộp thoại Giao. */
export function useTicketAssignees(branchId: string | null, enabled: boolean) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['ticket-assignees', branchId],
    enabled,
    queryFn: () =>
      rpc<{ id: string; display_name: string; role_names: string[]; role_codes: string[] }[]>(
        supabase,
        'list_ticket_assignees',
        { p_branch_id: branchId },
      ),
  });
}

/** Hạn mới nếu lưu Phân loại lại (app.preview_ticket_reclass_due, mig 1035): cùng công thức với lúc lưu; lựa chọn chưa hợp lệ thì null. */
export function useReclassDuePreview(
  ticketId: string | null,
  choice: { type: string; category: string; priority: string },
  enabled: boolean,
) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['ticket-reclass-due', ticketId, choice.type, choice.category, choice.priority],
    enabled: enabled && ticketId !== null && choice.category !== '' && choice.priority !== '',
    queryFn: () =>
      rpc<{ resolve_due_at: string; response_due_at: string } | null>(
        supabase,
        'preview_ticket_reclass_due',
        {
          p_id: ticketId,
          p_type: choice.type,
          p_category: choice.category,
          p_priority: choice.priority,
        },
      ),
  });
}

/** Người bị khiếu nại chọn được (app.list_complaint_subjects, mig 1035): mọi nhân sự của cơ sở ticket, giáo viên của lớp học sinh xếp trước. */
export function useComplaintSubjects(ticketId: string | null, enabled: boolean) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['complaint-subjects', ticketId],
    enabled: enabled && ticketId !== null,
    queryFn: () =>
      rpc<{ id: string; display_name: string; role_names: string[]; teaches_student: boolean }[]>(
        supabase,
        'list_complaint_subjects',
        { p_ticket_id: ticketId },
      ),
  });
}

/** Giao ticket cho đội và người phụ trách (app.assign_ticket); ticket Mới sang Đã giao. */
export function assignTicket(
  supabase: SupabaseClient,
  args: { id: string; team: string; assignee: string },
) {
  return rpc<null>(supabase, 'assign_ticket', {
    p_id: args.id,
    p_team: args.team,
    p_assignee: args.assignee,
  });
}

export type TicketCategory = {
  code: string;
  name: string;
  kind: 'GROUP' | 'SUBGROUP';
  parent_code: string | null;
  ticket_type: 'DN' | 'KN' | 'GV';
  default_priority: string | null;
  requires_student: boolean;
  /** Nghiệp vụ của nhóm con (NV): CHUYEN_LOP, BAO_LUU… ; null nếu không có. */
  business_type?: string | null;
  /** Tính chất (chỉ nhóm con ticket giáo viên): Cần hỗ trợ hoặc Phản ánh. */
  nature_code?: 'HO_TRO' | 'PHAN_ANH' | null;
};

/** Nhóm và nhóm con ticket cho ô chọn hai cấp khi tạo (khoảng trăm dòng, đổi hiếm nên giữ suốt phiên). */
export function useTicketCategories() {
  const supabase = useDb();
  return useQuery({
    queryKey: ['ticket-categories'],
    staleTime: Infinity,
    queryFn: async () => {
      const { data, error } = await supabase
        .schema('app')
        .from('ticket_category')
        .select(
          'code, name, kind, parent_code, ticket_type, default_priority, requires_student, nature_code, business_type',
        )
        .eq('is_active', true)
        .order('sort_order')
        .returns<TicketCategory[]>();
      if (error) throw errorOf(error);
      return data;
    },
  });
}

/** Tạo ticket (app.create_ticket); trả mã và id. */
export function createTicket(supabase: SupabaseClient, data: Record<string, unknown>) {
  return rpc<{ id: string; code: string }>(supabase, 'create_ticket', { p_data: data });
}

/** Sửa phần riêng khiếu nại (app.update_ticket_complaint): khoá nào có mới đổi; ô trống là xoá. */
export function updateTicketComplaint(
  supabase: SupabaseClient,
  id: string,
  data: Record<string, string | null>,
) {
  return rpc<null>(supabase, 'update_ticket_complaint', { p_id: id, p_data: data });
}

/** Sửa chung ticket (CSN03, migration 765): chỉ gửi khoá cần đổi; máy chủ kiểm quyền, khoá khi đóng/huỷ, ghi nhật ký. */
export function updateTicket(
  supabase: SupabaseClient,
  id: string,
  data: Partial<{
    title: string;
    description: string;
    channel_code: string;
    student_id: string;
    enrollment_id: string;
    solution_plan: string;
  }>,
) {
  return rpc<null>(supabase, 'update_ticket', { p_id: id, p_data: data });
}

/** Phân loại lại ticket: đổi loại (kèm nhóm con, lý do: migration 765), đổi nhóm con, đổi mức độ (migration 222). Hạn tính lại ở máy chủ. */
export async function reclassifyTicket(
  supabase: SupabaseClient,
  args: {
    id: string;
    type?: string;
    category?: string;
    priority?: string;
    reason?: string;
  },
) {
  if (args.type !== undefined && args.category !== undefined) {
    await rpc<null>(supabase, 'change_ticket_type', {
      p_id: args.id,
      p_type: args.type,
      p_category: args.category,
      ...(args.reason !== undefined && { p_reason: args.reason }),
    });
  } else if (args.category !== undefined) {
    await rpc<null>(supabase, 'change_ticket_category', {
      p_id: args.id,
      p_category: args.category,
    });
  }
  if (args.priority !== undefined) {
    await rpc<null>(supabase, 'change_ticket_priority', {
      p_id: args.id,
      p_priority: args.priority,
    });
  }
}
