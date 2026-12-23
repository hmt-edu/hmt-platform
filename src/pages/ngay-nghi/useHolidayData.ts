// Gọi dữ liệu QT-14 Ngày nghỉ lễ: đọc bảng holiday theo năm (lọc ở máy chủ, vài chục dòng mỗi năm), xem buổi bị ảnh hưởng qua list_holiday_sessions,
// ghi qua save_holiday và set_holiday_active (kiểm quyền và luật ở DB).
import { keepPreviousData, useQuery, useQueryClient } from '@tanstack/react-query';
import { useCallback } from 'react';
import type { SupabaseClient } from '@supabase/supabase-js';
import { rpc, useDb } from '../../lib/db';
import type { HolidayPage, HolidaySessions } from './holidayLogic';
import type { HolidayFilters } from './holidayFilters';

/** Buổi bị ảnh hưởng của một dòng (id) hoặc cả một lần thêm (batchId, mig 1054). */
export function useHolidaySessions(target: { id: string } | { batchId: string } | null) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['holiday-sessions', target],
    enabled: target !== null,
    queryFn: () =>
      target !== null && 'batchId' in target
        ? rpc<HolidaySessions>(supabase, 'list_holiday_batch_sessions', {
            p_batch_id: target.batchId,
          })
        : rpc<HolidaySessions>(supabase, 'list_holiday_sessions', { p_id: target?.id ?? null }),
  });
}

/** Thêm một lần cả khoảng ngày cho mọi cơ sở (branchIds rỗng) hoặc các cơ sở đã chọn (mig 1054). */
export function saveHolidayRange(
  supabase: SupabaseClient,
  input: { from: string; to: string; name: string; branchIds: string[] },
): Promise<{ batch_id: string; rows: number; affected_sessions: number }> {
  return rpc(supabase, 'save_holiday_range', {
    p_from: input.from,
    p_to: input.to,
    p_name: input.name,
    p_branch_ids: input.branchIds.length === 0 ? null : input.branchIds,
  });
}

/** Ngừng hoặc dùng lại mọi ngày của một lần thêm (mig 1054). */
export function setHolidayBatchActive(
  supabase: SupabaseClient,
  batchId: string,
  active: boolean,
): Promise<{ rows: number; affected_sessions: number }> {
  return rpc(supabase, 'set_holiday_batch_active', { p_batch_id: batchId, p_active: active });
}

export type SaveResult = { id: string; is_new: boolean; affected_sessions: number };

export function saveHoliday(
  supabase: SupabaseClient,
  input: { id: string | null; date: string; name: string; branchId: string | null },
): Promise<SaveResult> {
  return rpc<SaveResult>(supabase, 'save_holiday', {
    p_id: input.id,
    p_date: input.date,
    p_name: input.name,
    p_branch_id: input.branchId,
  });
}

export function setHolidayActive(
  supabase: SupabaseClient,
  id: string,
  active: boolean,
): Promise<{ id: string; is_active: boolean; affected_sessions: number }> {
  return rpc(supabase, 'set_holiday_active', { p_id: id, p_active: active });
}

export function useRefreshHolidays() {
  const client = useQueryClient();
  return useCallback(async () => {
    await client.invalidateQueries({ queryKey: ['holidays'] });
    await client.invalidateQueries({ queryKey: ['holiday-sessions'] });
  }, [client]);
}

/** Một trang danh sách ngày nghỉ đã gộp theo lần thêm (khuôn K03, mig 1062): lọc, sắp, phân trang ở máy chủ. */
export function useHolidayPage(
  filters: HolidayFilters,
  sort: string | null,
  offset: number,
  limit: number | null,
) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['holidays', 'page', filters, sort, offset, limit],
    enabled: limit !== null,
    placeholderData: keepPreviousData,
    queryFn: () =>
      rpc<HolidayPage>(supabase, 'list_holidays', {
        p_filters: filters,
        p_sort: sort,
        p_limit: limit,
        p_offset: offset,
      }),
  });
}
