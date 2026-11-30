// Tìm phụ huynh, học sinh cho form ticket (tạo CSN03_tao_moi, sửa CSN03): gọi list_parents, list_students ở máy chủ, chỉ trang đầu.
import { useQuery } from '@tanstack/react-query';
import { rpc, useDb, useIntSetting } from '../../lib/db';
import type { ComboOption } from '../../ui/Inputs';

type Person = {
  id: string;
  code: string;
  full_name: string;
  phone?: string | null;
  parent_name?: string;
  parent_id?: string | null;
};

/** Tìm phụ huynh hoặc học sinh ở máy chủ (list_parents, list_students); chỉ lấy trang đầu theo cỡ trang mặc định. */
export function usePeople(fn: 'list_parents' | 'list_students', query: string, enabled: boolean) {
  const supabase = useDb();
  const limit = useIntSetting('list_page_size_default');
  return useQuery({
    queryKey: ['ticket-people', fn, query, limit],
    enabled: enabled && limit !== null,
    queryFn: () =>
      rpc<{ rows: Person[] }>(supabase, fn, {
        p_filters: query === '' ? {} : { search: query },
        p_limit: limit,
        p_offset: 0,
      }),
  });
}

export const toPersonOption = (p: Person): ComboOption => ({
  value: p.id,
  label: p.full_name,
  hint: [p.code, p.parent_name ? `PH ${p.parent_name}` : p.phone].filter(Boolean).join(' · '),
  keywords: p.code,
});
