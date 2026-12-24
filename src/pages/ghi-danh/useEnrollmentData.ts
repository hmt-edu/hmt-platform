// Gọi dữ liệu cụm Ghi danh: danh sách, hàng chờ, bản ghi, sổ giờ (đọc, phân trang ở máy chủ), tuỳ chọn xếp lớp, xếp lớp.
import { keepPreviousData, useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import type { SupabaseClient } from '@supabase/supabase-js';
import { useCallback } from 'react';
import { rpc, useDb } from '../../lib/db';
import type { GroupCounts } from '../lead/leadTypes';
import type {
  AssignOptions,
  EnrollmentPage,
  EnrollmentRecord,
  LedgerPage,
  MatchingClass,
  OrderLineClass,
} from './enrollTypes';

export type EnrollFilters = Record<string, unknown>;

export function useEnrollmentPage(
  filters: EnrollFilters,
  sort: string | undefined,
  offset: number,
  limit: number | null,
  enabled = true,
) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['enrollment-list', filters, sort ?? null, offset, limit],
    enabled: enabled && limit !== null,
    placeholderData: keepPreviousData,
    queryFn: () =>
      rpc<EnrollmentPage>(supabase, 'enrollment_list', {
        p_filters: filters,
        p_sort: sort ?? 'code_desc',
        p_limit: limit,
        p_offset: offset,
      }),
  });
}

export function useEnrollmentRecord(id: string | undefined) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['enrollment-record', id],
    enabled: id !== undefined,
    retry: false,
    queryFn: () => rpc<EnrollmentRecord>(supabase, 'enrollment_record', { p_id: id }),
  });
}

export function useEnrollmentLedger(id: string | undefined, offset: number, limit: number | null) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['enrollment-ledger', id, offset, limit],
    enabled: id !== undefined && limit !== null,
    placeholderData: keepPreviousData,
    retry: false,
    queryFn: () =>
      rpc<LedgerPage>(supabase, 'enrollment_ledger', {
        p_id: id,
        p_limit: limit,
        p_offset: offset,
      }),
  });
}

/** Tuỳ chọn xếp lớp (GD-03): chỉ gọi khi hộp thoại mở. */
export function useAssignOptions(enrollmentId: string | null) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['enrollment-assign-options', enrollmentId],
    enabled: enrollmentId !== null,
    retry: false,
    staleTime: 0,
    gcTime: 0,
    queryFn: () =>
      rpc<AssignOptions>(supabase, 'enrollment_assign_options', { p_enrollment_id: enrollmentId }),
  });
}

export function assignEnrollments(
  supabase: SupabaseClient,
  entries: { enrollment_id: string; class_id: string; start_date: string }[],
): Promise<number> {
  return rpc<number>(supabase, 'assign_enrollments_to_classes', { p_entries: entries });
}

/** Lớp phù hợp cho một dòng đơn (BH-08): theo gói và cơ sở của đơn. Chỉ gọi khi hộp thoại mở. */
export function useMatchingClasses(packageId: string | null, branchId: string | null) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['matching-classes', packageId, branchId],
    enabled: packageId !== null,
    retry: false,
    staleTime: 0,
    gcTime: 0,
    queryFn: () =>
      rpc<MatchingClass[]>(supabase, 'enrollment_matching_classes', {
        p_package_id: packageId,
        p_branch_id: branchId,
        p_student_id: null,
      }),
  });
}

export function useOrderLineClasses(orderId: string | undefined) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['order-line-classes', orderId],
    enabled: orderId !== undefined,
    retry: false,
    queryFn: () => rpc<OrderLineClass[]>(supabase, 'order_line_classes', { p_order_id: orderId }),
  });
}

export function setOrderLineClass(
  supabase: SupabaseClient,
  orderId: string,
  lineNo: number,
  classId: string | null,
  start: string | null,
): Promise<void> {
  return rpc<void>(supabase, 'set_order_line_class', {
    p_order_id: orderId,
    p_line_no: lineNo,
    p_class_id: classId,
    p_start: start,
  });
}

/** Làm mới mọi dữ liệu ghi danh đang giữ trong bộ nhớ đệm (sau khi xếp lớp). */
export function useRefreshEnrollments() {
  const queryClient = useQueryClient();
  return useCallback(async () => {
    await Promise.all(
      ['enrollment-list', 'enrollment-record', 'enrollment-ledger'].map((key) =>
        queryClient.invalidateQueries({ queryKey: [key] }),
      ),
    );
  }, [queryClient]);
}

export type AdjustArgs = { hours: number; reason: string; note: string | null };
/** Điều chỉnh giờ: thêm dòng ngược dấu vào sổ giờ (app.adjust_enrollment_hours, GD-05, R-GD-04). Trả số dư mới. Luật do máy chủ quyết (R-GD-18). */
export function useAdjustHours(enrollmentId: string) {
  const supabase = useDb();
  const refresh = useRefreshEnrollments();
  return useMutation({
    mutationFn: (a: AdjustArgs) =>
      rpc<number>(supabase, 'adjust_enrollment_hours', {
        p_enrollment_id: enrollmentId,
        p_hours: a.hours,
        p_reason_code: a.reason,
        p_note: a.note,
      }),
    onSuccess: () => refresh(),
  });
}

/** Khối «Em có N ghi danh ở lớp này» (GD-02): các ghi danh khác của cùng học sinh ở cùng lớp, kèm tổng giờ còn của lớp. */
export type SameClassPeers = {
  class_id: string | null;
  class_code: string | null;
  total_remaining: number | null;
  peers: { id: string; code: string; remaining: number }[];
};

export function useSameClassPeers(id: string | undefined) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['enrollment-peers', id],
    enabled: id !== undefined,
    retry: false,
    queryFn: () => rpc<SameClassPeers>(supabase, 'enrollment_same_class_peers', { p_id: id }),
  });
}

/** Đếm nhóm cho Group By (một đến hai cấp), tính ở máy chủ. */
export function useEnrollmentGroupCounts(filters: EnrollFilters, fields: string[]) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['enrollment-groups', filters, fields],
    enabled: fields.length > 0,
    placeholderData: keepPreviousData,
    retry: false,
    queryFn: () =>
      rpc<GroupCounts>(supabase, 'enrollment_group_counts', {
        p_filters: filters,
        p_fields: fields,
      }),
  });
}

/** Số ghi danh đang lệch lịch (chip «Lệch lịch» kèm số): một lần gọi lấy tổng, không tải dòng. Lỗi thì chip không có số. */
export function useEnrollmentOffCount() {
  const supabase = useDb();
  return useQuery({
    queryKey: ['enrollment-list', 'off-count'],
    retry: false,
    queryFn: () =>
      rpc<EnrollmentPage>(supabase, 'enrollment_list', {
        p_filters: { schedule_off: true },
        p_limit: 1,
        p_offset: 0,
      }),
    select: (page) => page.total,
  });
}

/** Số ghi danh nạp còn dấu «Cần kiểm giờ» (chip kèm số, mig 1098, Q-192): một lần gọi lấy tổng. Lỗi thì chip không có số. */
export function useEnrollmentHoursCheckCount() {
  const supabase = useDb();
  return useQuery({
    queryKey: ['enrollment-list', 'hours-check-count'],
    retry: false,
    queryFn: () =>
      rpc<EnrollmentPage>(supabase, 'enrollment_list', {
        p_filters: { hours_check: true },
        p_limit: 1,
        p_offset: 0,
      }),
    select: (page) => page.total,
  });
}

/** Tình trạng «Lệch lịch» của MỘT ghi danh: đọc các ghi danh của cùng học sinh (ít dòng) rồi lấy đúng dòng của nó. */
export function useEnrollmentOff(id: string | undefined, studentId: string | undefined) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['enrollment-list', 'off', id],
    enabled: id !== undefined && studentId !== undefined,
    retry: false,
    queryFn: () =>
      rpc<EnrollmentPage>(supabase, 'enrollment_list', {
        p_filters: { student_id: studentId },
        p_offset: 0,
      }),
    select: (page) => {
      const row = page.rows.find((r) => r.id === id);
      return row?.schedule_off ? { reason: row.schedule_off_reason ?? null } : null;
    },
  });
}

/** Chọn lại buổi vào lớp: đổi ngày vào lớp sang buổi vận hành chọn (app.reselect_enrollment_start). Luật do máy chủ quyết. */
export function useReselectStart(enrollmentId: string) {
  const supabase = useDb();
  const refresh = useRefreshEnrollments();
  return useMutation({
    mutationFn: (start: string) =>
      rpc<void>(supabase, 'reselect_enrollment_start', {
        p_enrollment_id: enrollmentId,
        p_start: start,
      }),
    onSuccess: () => refresh(),
  });
}

/** Giữ ngày vào lớp, đã báo phụ huynh; ghi chú bắt buộc (app.confirm_schedule_off). */
export function useConfirmScheduleOff(enrollmentId: string) {
  const supabase = useDb();
  const refresh = useRefreshEnrollments();
  return useMutation({
    mutationFn: (note: string) =>
      rpc<void>(supabase, 'confirm_schedule_off', { p_enrollment_id: enrollmentId, p_note: note }),
    onSuccess: () => refresh(),
  });
}

/** Bấm «Đã kiểm» giờ của ghi danh nạp (app.mark_enrollment_hours_checked, mig 1097, Q-192): ghi chú bắt buộc; quyền, luật do máy chủ quyết. */
export function useMarkHoursChecked(enrollmentId: string) {
  const supabase = useDb();
  const refresh = useRefreshEnrollments();
  return useMutation({
    mutationFn: (note: string) =>
      rpc<unknown>(supabase, 'mark_enrollment_hours_checked', {
        p_enrollment_id: enrollmentId,
        p_note: note,
      }),
    onSuccess: () => refresh(),
  });
}

/** Trần giờ mỗi lần điều chỉnh của cơ sở (tham số hours_adjust_max_per_call, app.get_setting theo cơ sở) để hộp Điều chỉnh giờ báo trước; máy chủ vẫn chặn. */
export function useAdjustMaxHours(branchId: string | undefined) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['setting', 'hours_adjust_max_per_call', branchId ?? null],
    staleTime: Infinity,
    queryFn: async () => {
      const v = await rpc<string | null>(supabase, 'get_setting', {
        p_key: 'hours_adjust_max_per_call',
        p_branch_id: branchId ?? null,
      });
      const n = v === null ? NaN : Number(v);
      return Number.isFinite(n) ? n : null;
    },
  });
}

/** Kết quả xem trước xếp một ghi danh vào lớp (mig 1063): ok, hoặc mã lỗi HMT_* và câu tiếng Việt. */
export type AssignPrecheck = {
  enrollment_id: string;
  ok: boolean;
  code: string | null;
  message: string | null;
};

/** Buổi sắp tới của lớp đích để chọn «Ngày vào lớp» ở hộp Xếp n em (mig 1063). Chỉ gọi khi hộp mở. */
export function useClassAssignDates(classId: string | null) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['class-assign-dates', classId],
    enabled: classId !== null,
    retry: false,
    staleTime: 0,
    gcTime: 0,
    queryFn: () =>
      rpc<MatchingClass['upcoming']>(supabase, 'class_assign_dates', { p_class_id: classId }),
  });
}

/** Xem trước từng em xếp được vào lớp không (mig 1063, chỉ đọc). Gọi lại mỗi khi đổi ngày vào lớp. */
export function useAssignPrecheck(classId: string | null, enrollmentIds: string[], date: string) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['class-assign-precheck', classId, enrollmentIds, date],
    enabled: classId !== null && enrollmentIds.length > 0 && date !== '',
    retry: false,
    staleTime: 0,
    gcTime: 0,
    queryFn: () =>
      rpc<AssignPrecheck[]>(supabase, 'class_assign_precheck', {
        p_class_id: classId,
        p_enrollment_ids: enrollmentIds,
        p_start_date: date,
      }),
  });
}

/** Mig 1099 (Q-192): số cho hộp «Sửa tiền đầu kỳ», do máy chủ tính (app.opening_amount_numbers, cùng công thức compute_refund). */
export type OpeningAmountPlan = {
  old_amount: number | null;
  new_amount: number;
  opening_hours: number | null;
  unit_price: number | null;
  hours_used: number;
  prior_refund: number;
  remaining_now: number | null;
  creates_order: boolean;
  sets_hours_unknown: boolean;
  status: 'DOI' | 'GIU';
};

/** Xem trước Sửa tiền đầu kỳ (chỉ đọc). Lỗi luật (đã đóng, phiếu mở…) trả về để hộp hiện thẳng. */
export function useOpeningAmountPreview(enrollmentId: string, amount: number | null) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['enrollment-opening-amount', enrollmentId, amount],
    queryFn: () =>
      rpc<OpeningAmountPlan>(supabase, 'preview_enrollment_opening_amount', {
        p_enrollment_id: enrollmentId,
        p_amount: amount,
      }),
    enabled: amount !== null,
    placeholderData: keepPreviousData,
    retry: false,
  });
}

export function useSetOpeningAmount(enrollmentId: string) {
  const supabase = useDb();
  const refresh = useRefreshEnrollments();
  return useMutation({
    mutationFn: (a: { amount: number; reason: string }) =>
      rpc<OpeningAmountPlan>(supabase, 'set_enrollment_opening_amount', {
        p_enrollment_id: enrollmentId,
        p_amount: a.amount,
        p_reason: a.reason,
      }),
    onSuccess: () => refresh(),
  });
}
