// Lựa chọn của một danh mục (tên do máy chủ cấu hình) cho ô lọc ở cổng Giáo viên.
import { useQuery } from '@tanstack/react-query';
import { toHmtError, useDb } from '../../lib/db';

const NONE: { value: string; label: string }[] = [];

export function useCatalogOptions(catalogCode: string) {
  const supabase = useDb();
  const query = useQuery({
    queryKey: ['gv-catalog-options', catalogCode],
    staleTime: Infinity,
    queryFn: async () => {
      const { data, error } = await supabase
        .schema('app')
        .from('catalog_item')
        .select('code, name')
        .eq('catalog_code', catalogCode)
        .order('sort_order');
      if (error) throw toHmtError(error);
      return ((data ?? []) as { code: string; name: string }[]).map((c) => ({
        value: c.code,
        label: c.name,
      }));
    },
  });
  return query.data ?? NONE;
}
