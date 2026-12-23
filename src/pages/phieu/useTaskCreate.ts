// Dữ liệu biểu mẫu tạo phiếu từ chi tiết ticket: trường hồ sơ sửa được (cấu hình) và gọi app.create_ticket_task.
import type { SupabaseClient } from '@supabase/supabase-js';
import { useQuery } from '@tanstack/react-query';
import { errorOf, rpc, useDb } from '../../lib/db';
import type {
  DestBranch,
  FeeTransferOrder,
  FeeTransferPreview,
  HoldPreview,
  StopMoneyPreview,
  TaskOptions,
} from './businessTaskForm';
import type { TaskRoute } from './routeNote';
import type { TaskFieldDef } from './taskForm';

/** Trường hồ sơ sửa được bằng phiếu Cập nhật hồ sơ (cấu hình app.ticket_task_field), cho biểu mẫu tạo phiếu. */
export function useTaskFields(enabled: boolean) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['task-fields'],
    enabled,
    staleTime: Infinity,
    queryFn: async () => {
      const { data, error } = await supabase
        .schema('app')
        .from('ticket_task_field')
        .select('entity, field_code, label')
        .eq('is_active', true)
        .order('entity')
        .order('label')
        .returns<TaskFieldDef[]>();
      if (error) throw errorOf(error);
      return data;
    },
  });
}

/** Lý do hoàn phí (danh mục REFUND_REASON) cho phiếu Hoàn học phí; danh mục nhỏ, đọc một lần. */
export function useRefundReasons(enabled: boolean) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['refund-reasons'],
    enabled,
    staleTime: Infinity,
    queryFn: async () => {
      const { data, error } = await supabase
        .schema('app')
        .from('catalog_item')
        .select('code, name')
        .eq('catalog_code', 'REFUND_REASON')
        .eq('is_active', true)
        .order('sort_order')
        .order('name')
        .returns<{ code: string; name: string }[]>();
      if (error) throw errorOf(error);
      return data;
    },
  });
}

/** Tạo phiếu ở bước Nháp (app.create_ticket_task); trả id và mã phiếu. */
export function createTicketTask(
  supabase: SupabaseClient,
  args: { ticketId: string; type: string; reason: string; payload: unknown },
) {
  return rpc<{ id: string; code: string }>(supabase, 'create_ticket_task', {
    p_ticket_id: args.ticketId,
    p_type: args.type,
    p_reason: args.reason,
    p_payload: args.payload,
  });
}

/** Gửi phiếu Nháp đi duyệt (app.submit_ticket_task); dùng ngay sau khi tạo ở nút «Tạo và gửi duyệt». */
export function submitTicketTask(supabase: SupabaseClient, id: string) {
  return rpc<null>(supabase, 'submit_ticket_task', { p_id: id });
}

/** Tuỳ chọn cho biểu mẫu Bảo lưu, Chuyển lớp (app.get_task_form_options): ghi danh của học sinh, lý do, lớp mới. */
export function useTaskOptions(ticketId: string, enabled: boolean) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['task-options', ticketId],
    enabled,
    queryFn: () => rpc<TaskOptions>(supabase, 'get_task_form_options', { p_ticket_id: ticketId }),
  });
}

/** Bảng xem trước Chuyển phí (app.preview_fee_transfer, migration 621); tham khảo, không ghi gì. Lỗi nghiệp vụ (đơn nhận nhỏ hơn giá trị chuyển) hiện bằng query.error. */
export function useFeeTransferPreview(
  enrollmentId: string,
  orderId: string,
  enabled: boolean,
  toParentId = '',
) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['fee-transfer-preview', enrollmentId, orderId, toParentId],
    enabled: enabled && enrollmentId !== '',
    retry: false,
    queryFn: () =>
      rpc<FeeTransferPreview>(supabase, 'preview_fee_transfer', {
        p_enrollment_id: enrollmentId,
        p_to_parent_id: toParentId === '' ? null : toParentId,
        p_order_id: orderId === '' ? null : orderId,
      }),
  });
}

/** Xem trước phiếu Bảo lưu trong hộp Tạo phiếu (app.preview_enrollment_hold, mig 1055): giờ giữ, buổi nghỉ. Chỉ đọc; null thì không gọi. */
export function useHoldPreview(
  args: { enrollmentId: string; start: string; ret: string } | null,
  enabled: boolean,
) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['hold-preview', args?.enrollmentId, args?.start, args?.ret],
    enabled: enabled && args !== null,
    retry: false,
    queryFn: () =>
      rpc<HoldPreview>(supabase, 'preview_enrollment_hold', {
        p_enrollment_id: args?.enrollmentId,
        p_start: args?.start,
        p_return: args?.ret,
      }),
  });
}

/** Tiền xem trước của phiếu Dừng học, Hoàn học phí (app.preview_stop_task_money, migration 632); chỉ đọc, tính lại từ dữ liệu hiện tại. */
export function useStopMoneyPreview(taskId: string, enabled: boolean) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['stop-money-preview', taskId],
    enabled,
    retry: false,
    queryFn: () =>
      rpc<StopMoneyPreview>(supabase, 'preview_stop_task_money', { p_task_id: taskId }),
  });
}

/**
 * Tiền hoàn xem trước trong hộp Tạo phiếu Hoàn học phí (app.preview_refund_task, mig 1043): chưa có phiếu nên tính
 * theo ticket, ghi danh, loại và giờ đang chọn. Chỉ đọc; số do DB tính bằng đúng hàm tính hoàn phí.
 */
export function useRefundDraftPreview(
  ticketId: string,
  enrollmentId: string,
  kind: string,
  hours: number | null,
  enabled: boolean,
) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['refund-draft-preview', ticketId, enrollmentId, kind, hours],
    enabled,
    retry: false,
    queryFn: () =>
      rpc<StopMoneyPreview>(supabase, 'preview_refund_task', {
        p_ticket_id: ticketId,
        p_enrollment_id: enrollmentId,
        p_kind: kind,
        p_hours: hours,
      }),
  });
}

/** Đơn chọn làm «Đơn nhận» của Chuyển phí (app.list_fee_transfer_orders). */
export function useFeeTransferOrders(enrollmentId: string, enabled: boolean) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['fee-transfer-orders', enrollmentId],
    enabled: enabled && enrollmentId !== '',
    queryFn: () =>
      rpc<FeeTransferOrder[]>(supabase, 'list_fee_transfer_orders', {
        p_enrollment_id: enrollmentId,
        p_to_parent_id: null,
      }),
  });
}

/** Cơ sở dạy học đang hoạt động để chọn cơ sở mới khi Chuyển cơ sở (bảng nhỏ, vài cơ sở; không lấy phòng ban/hội sở). */
export function useDestBranches(enabled: boolean) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['task-dest-branches'],
    enabled,
    staleTime: Infinity,
    queryFn: async () => {
      const { data, error } = await supabase
        .schema('app')
        .from('branch')
        .select('id, code, name')
        .eq('is_active', true)
        .eq('is_office', false)
        .order('sort_order')
        .order('code')
        .returns<DestBranch[]>();
      if (error) throw errorOf(error);
      return data;
    },
  });
}

/** Đường duyệt thật của phiếu sẽ tạo từ ticket (app.preview_task_route, A-1205-03): cấp, vai, tên người duyệt dự kiến. Chỉ đọc; lỗi thì không hiện câu (hộp thoại vẫn dùng được). */
export function useTaskRoute(ticketId: string, destBranchId: string, enabled: boolean) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['task-route', ticketId, destBranchId],
    enabled,
    retry: false,
    queryFn: () =>
      rpc<TaskRoute | null>(supabase, 'preview_task_route', {
        p_ticket_id: ticketId,
        p_dest_branch_id: destBranchId === '' ? null : destBranchId,
      }),
  });
}

/** Bảng tính Chuyển phí của phiếu (app.preview_fee_transfer_task, migration 791): tính từ dữ liệu chụp trong phiếu, người duyệt xem được; `error` khác null khi chưa tính được. */
export function useFeeTransferTaskPreview(taskId: string, enabled: boolean) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['fee-transfer-task-preview', taskId],
    enabled,
    retry: false,
    queryFn: () =>
      rpc<(FeeTransferPreview & { error: null }) | { error: string }>(
        supabase,
        'preview_fee_transfer_task',
        { p_task_id: taskId },
      ),
  });
}
