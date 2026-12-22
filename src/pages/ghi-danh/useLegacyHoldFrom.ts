// «Bảo lưu từ ngày» của dữ liệu cũ (mig 990): ghi danh nạp ở Bảo lưu có ngày bắt đầu nhưng không có hạn. Không phải bảo lưu thật.
import { useQuery } from '@tanstack/react-query';
import { errorOf, useDb } from '../../lib/db';

/** Một lần gọi cho cả trang (theo danh sách id ghi danh đang hiện), không gọi theo từng dòng. Trả Map id → ngày (yyyy-mm-dd). */
export function useLegacyHoldFrom(enrollmentIds: string[]) {
  const supabase = useDb();
  const ids = [...new Set(enrollmentIds)].sort();
  return useQuery({
    queryKey: ['enrollment-legacy-hold-from', ids],
    enabled: ids.length > 0,
    staleTime: 60_000, // allow-number: giữ 1 phút trong phiên, dữ liệu nạp ít đổi
    queryFn: async () => {
      const { data, error } = await supabase
        .schema('app')
        .from('enrollment')
        .select('id, legacy_hold_from')
        .in('id', ids)
        .not('legacy_hold_from', 'is', null)
        .returns<{ id: string; legacy_hold_from: string }[]>();
      if (error) throw errorOf(error);
      return new Map((data ?? []).map((r) => [r.id, r.legacy_hold_from]));
    },
  });
}

/** Nhãn chung cho hai màn: «Bảo lưu từ dd/mm/yyyy · chưa có hạn». */
export function legacyHoldLabel(date: string, formatDate: (d: string) => string): string {
  return `Bảo lưu từ ${formatDate(date)} · chưa có hạn`;
}
