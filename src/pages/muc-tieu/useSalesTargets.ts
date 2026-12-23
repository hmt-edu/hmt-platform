// Gọi dữ liệu CH-10 Mục tiêu tháng: một lần gọi đọc cả bảng (rpc get_sales_targets, mig 916),
// lưu qua app.save_sales_targets (mig 911, kiểm quyền và ghi nhật ký ở DB), lịch sử qua list_sales_target_history.
import { keepPreviousData, useQuery } from '@tanstack/react-query';
import type { SupabaseClient } from '@supabase/supabase-js';
import { rpc, useDb } from '../../lib/db';
import type { SalesTargetData, SalesTargetHistoryRow, TargetKind } from './salesTargetLogic';

export function useSalesTargets(month: string, branchId: string | undefined) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['sales-targets', branchId, month],
    enabled: branchId !== undefined,
    queryFn: () =>
      rpc<SalesTargetData>(supabase, 'get_sales_targets', {
        p_month: month,
        p_branch_id: branchId,
      }),
  });
}

export function saveSalesTargets(
  supabase: SupabaseClient,
  month: string,
  branchId: string,
  rows: { user_id: string; kind: TargetKind; value: string }[],
): Promise<number> {
  return rpc<number>(supabase, 'save_sales_targets', {
    p_month: month,
    p_branch_id: branchId,
    p_rows: rows,
  });
}

export function useSalesTargetHistory(
  branchId: string | undefined,
  offset: number,
  limit: number | null,
  enabled: boolean,
) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['sales-target-history', branchId, offset, limit],
    enabled: enabled && branchId !== undefined && limit !== null,
    placeholderData: keepPreviousData,
    queryFn: () =>
      rpc<{ total: number; rows: SalesTargetHistoryRow[] }>(supabase, 'list_sales_target_history', {
        p_branch_id: branchId,
        p_limit: limit,
        p_offset: offset,
      }),
  });
}
