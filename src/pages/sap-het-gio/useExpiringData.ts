// GD-07: một lần gọi rpc cho một trang danh sách (lọc, phân trang ở máy chủ: app.list_expiring_enrollments).
import { keepPreviousData, useQuery } from '@tanstack/react-query';
import { rpc, useDb } from '../../lib/db';
import type { GroupCounts } from '../lead/leadTypes';
import type { ExpiringPage } from './expiringLogic';

/** Bộ lọc gửi máy chủ; branch_id là cơ sở đang xem ở thanh trên (mig 940, UX-K02), trống là mọi cơ sở trong phạm vi. */
export type ExpiringFilters = { status: string[] | null; search: string; branch_id?: string };

export function useExpiringPage(
  filters: ExpiringFilters,
  offset: number,
  limit: number | null,
  enabled = true,
) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['expiring-enrollments', filters, offset, limit],
    retry: false,
    enabled: enabled && limit !== null,
    placeholderData: keepPreviousData,
    queryFn: () =>
      rpc<ExpiringPage>(supabase, 'list_expiring_enrollments', {
        p_filters: filters,
        p_limit: limit,
        p_offset: offset,
      }),
  });
}

/** Số dòng theo trường nhóm (Group By ở máy chủ, tối đa hai cấp): app.expiring_group_counts, bộ lọc giống list_expiring_enrollments. */
export function useExpiringGroupCounts(filters: ExpiringFilters, fields: string[]) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['expiring-groups', filters, fields],
    retry: false,
    enabled: fields.length > 0,
    placeholderData: keepPreviousData,
    queryFn: () =>
      rpc<GroupCounts>(supabase, 'expiring_group_counts', { p_filters: filters, p_fields: fields }),
  });
}
