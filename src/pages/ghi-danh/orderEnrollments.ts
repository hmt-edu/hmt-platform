// Ô «Ghi danh» ở bản ghi Phiếu thu và Đơn hàng. Ghi danh nối với ĐƠN (R-GD-01: mỗi dòng đơn một ghi danh), không nối phiếu thu:
// đọc thẳng app.enrollment theo order_id, RLS enrollment_read lọc theo quyền Ghi danh · Xem.
import { useQuery } from '@tanstack/react-query';
import { fetchRows, useDb } from '../../lib/db';
import type { SmartItem } from '../../record/Detail';

export type OrderEnrollments = { total: number; onlyId: string | null };

export function useOrderEnrollments(orderId: string | undefined, enabled: boolean) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['order-enrollments', orderId],
    enabled: enabled && orderId !== undefined,
    retry: false,
    queryFn: async (): Promise<OrderEnrollments> => {
      const { rows, total } = await fetchRows<{ id: string }>(
        supabase
          .schema('app')
          .from('enrollment')
          .select('id', { count: 'exact' })
          .eq('order_id', orderId ?? '')
          .limit(1),
      );
      return { total, onlyId: total === 1 ? (rows[0]?.id ?? null) : null };
    },
  });
}

type SmartInput = {
  orderId: string | undefined;
  orderCode: string | undefined;
  /** Người xem có Ghi danh · Xem. */
  canView: boolean;
  data: OrderEnrollments | undefined;
  open: (path: string) => void;
};

/** Nút số đếm «Ghi danh»: một ghi danh mở thẳng bản ghi, còn lại mở danh sách lọc theo đơn; phiếu không có đơn hiện «—». */
export function orderEnrollmentSmartItem({
  orderId,
  orderCode,
  canView,
  data,
  open,
}: SmartInput): SmartItem {
  const base = { key: 'ghi-danh', label: 'Ghi danh', icon: 'classes' as const };
  if (canView && orderId === undefined)
    return {
      ...base,
      count: 0,
      countText: '—',
      unavailable: 'Phiếu thu nợ đầu kỳ không có đơn',
      onOpen: () => undefined,
    };
  return {
    ...base,
    count: data?.total ?? 0,
    // Không có quyền, đang tải hoặc đọc lỗi thì ẩn, không hiện «0» sai.
    hidden: !canView || !data,
    onOpen: () =>
      open(
        data?.onlyId
          ? `/crm/ghi-danh/${data.onlyId}`
          : `/crm/ghi-danh?don=${orderId ?? ''}&ma=${encodeURIComponent(orderCode ?? '')}`,
      ),
  };
}
