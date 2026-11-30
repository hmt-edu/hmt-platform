// Tên mức độ ticket lấy từ danh mục Mức độ ticket (Khẩn, Cao, Thường, Thấp; R-V2-26), không viết cứng. Dùng chung bảng và chi tiết Hỗ trợ.
import { useQuery } from '@tanstack/react-query';
import { toHmtError, useDb } from '../../lib/db';

export function useTicketPriorityNames(): (code: string) => string {
  const supabase = useDb();
  const priorities = useQuery({
    queryKey: ['gv-ticket-priorities'],
    staleTime: Infinity,
    queryFn: async (): Promise<Map<string, string>> => {
      const { data, error } = await supabase
        .schema('app')
        .from('catalog_item')
        .select('code, name')
        .eq('catalog_code', 'TICKET_PRIORITY');
      if (error) throw toHmtError(error);
      const rows = (data ?? []) as { code: string; name: string }[];
      return new Map(rows.map((c) => [c.code, c.name]));
    },
  });
  return (code: string) => priorities.data?.get(code) ?? code;
}
