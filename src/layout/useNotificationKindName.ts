// Tên loại thông báo từ danh mục NOTIFICATION_KIND (mig 1106): ô nổi gộp ghi «5 cơ hội mới». Đọc một lần, giữ suốt phiên.
import { useQuery } from '@tanstack/react-query';
import { useCallback } from 'react';
import { useDb } from '../lib/db';

export function useNotificationKindName(): (kind: string) => string | null {
  const supabase = useDb();
  const q = useQuery({
    queryKey: ['notification-kind-names'],
    staleTime: Infinity,
    queryFn: async () => {
      const { data, error } = await supabase
        .schema('app')
        .from('catalog_item')
        .select('code, name')
        .eq('catalog_code', 'NOTIFICATION_KIND');
      if (error) throw error;
      return new Map((data ?? []).map((r: { code: string; name: string }) => [r.code, r.name]));
    },
  });
  const names = q.data;
  return useCallback((kind: string) => names?.get(kind) ?? null, [names]);
}
