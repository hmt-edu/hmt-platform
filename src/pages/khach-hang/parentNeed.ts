// «Nhu cầu» ở hồ sơ phụ huynh (canvas a8d7 KH02_360; Chat 18:53 23/12 cho làm lại #939; cách lấy Chat chốt 30/11):
// CHỈ ĐỌC, là ô nhu cầu của cơ hội mới nhất (theo ngày tạo) của phụ huynh; không thêm cột.
// Một lần đọc qua list_opportunities (lọc parent_id, sắp created_desc, 1 dòng) nên theo đúng quyền Cơ hội · Xem:
// người chỉ xem được cơ sở mình thì thấy cơ hội mới nhất ở cơ sở đó; không có quyền thì «—».
import { useQuery } from '@tanstack/react-query';
import { rpc, useDb } from '../../lib/db';
import { useAccess } from '../../nav/AccessContext';
import type { OpportunityPage } from '../co-hoi/oppTypes';

const NONE = '—';

export type NeedState = {
  allowed: boolean;
  pending: boolean;
  failed: boolean;
  need: string | null | undefined;
};

/** Chữ hiện ở dòng «Nhu cầu». Đang tải hoặc lỗi thì nói rõ, không giả làm «không có». */
export function needText({ allowed, pending, failed, need }: NeedState): string {
  if (!allowed) return NONE;
  if (failed) return 'Không tải được';
  if (pending) return 'Đang tải…';
  return need?.trim() ? need : NONE;
}

export function useParentNeed(parentId: string): string {
  const supabase = useDb();
  const allowed = useAccess().can('OPPORTUNITY', 'XEM');
  const latest = useQuery({
    // Đặt dưới gốc 'parent-record' để nút làm mới hồ sơ (useRefreshCustomers) tải lại cả dòng này.
    queryKey: ['parent-record', parentId, 'latest-need'],
    enabled: allowed,
    retry: false,
    queryFn: () =>
      rpc<OpportunityPage>(supabase, 'list_opportunities', {
        p_filters: { parent_id: parentId },
        p_sort: 'created_desc',
        p_limit: 1,
        p_offset: 0,
      }),
  });
  return needText({
    allowed,
    pending: latest.isPending,
    failed: latest.isError,
    need: latest.data?.rows[0]?.need,
  });
}
