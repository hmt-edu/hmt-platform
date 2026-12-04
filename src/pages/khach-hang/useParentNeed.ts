// «Nhu cầu» ở hồ sơ phụ huynh (D-30-10, Chat chốt cách B 30/11): CHỈ ĐỌC, lấy ô nhu cầu của cơ hội mới nhất (theo ngày tạo) của phụ huynh; không thêm cột.
// Hai lần đọc qua hàm sẵn có (list_opportunities, get_opportunity) nên theo đúng quyền Cơ hội · Xem: người chỉ xem được cơ sở mình thì là cơ hội mới nhất ở cơ sở đó.
import { useQuery } from '@tanstack/react-query';
import { rpc, useDb } from '../../lib/db';
import { useAccess } from '../../nav/AccessContext';
import { useOpportunity } from '../co-hoi/useOppData';
import type { OpportunityPage } from '../co-hoi/oppTypes';

const NONE = '—';

export type NeedState = { pending: boolean; failed: boolean; need: string | null | undefined };

/** Chữ hiện ở dòng «Nhu cầu». Đang tải hoặc lỗi thì nói rõ, không giả làm «không có». */
export function needText({ pending, failed, need }: NeedState): string {
  if (failed) return 'Không tải được';
  if (pending) return 'Đang tải…';
  return need?.trim() ? need : NONE;
}

export function useParentNeed(parentId: string): string {
  const supabase = useDb();
  const allowed = useAccess().can('OPPORTUNITY', 'XEM');
  const latest = useQuery({
    queryKey: ['parent-record', 'latest-opportunity', parentId],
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
  const id = latest.data?.rows[0]?.id;
  const record = useOpportunity(id, allowed);
  return needText({
    pending: allowed && (latest.isPending || (id !== undefined && record.isPending)),
    failed: latest.isError || record.isError,
    need: record.data?.need,
  });
}
