// Bảo lưu theo dữ liệu cũ (mig 990, Chat 00:23 23/12): ghi danh nạp từ dữ liệu cũ (có legacy_ref) đang Bảo lưu, thường KHÔNG có ngày
// bắt đầu lẫn ngày học lại. Không phải bảo lưu thật: cơ sở lập phiếu Bảo lưu để bổ sung.
import { useQuery } from '@tanstack/react-query';
import { errorOf, useDb } from '../../lib/db';

/** Một lần gọi cho cả trang (theo danh sách id ghi danh đang hiện), không gọi theo từng dòng.
 *  Trả Map id → ngày bắt đầu cũ (yyyy-mm-dd) hoặc null khi dữ liệu cũ không có ngày; ghi danh không thuộc trường hợp này thì không có trong Map.
 *  Đã có bản ghi bảo lưu thì không có trong Map. */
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
        .eq('status_code', 'BAO_LUU')
        .not('legacy_ref', 'is', null)
        .returns<{ id: string; legacy_hold_from: string | null }[]>();
      if (error) throw errorOf(error);
      const rows = data ?? [];
      if (rows.length === 0) return new Map<string, string | null>();
      // Đã có bản ghi bảo lưu (lập phiếu rồi) thì không còn là trường hợp dữ liệu cũ (như app.enrollment_is_legacy_hold). Một lần gọi nữa cho cả trang.
      const holds = await supabase
        .schema('app')
        .from('enrollment_hold')
        .select('enrollment_id')
        .in(
          'enrollment_id',
          rows.map((r) => r.id),
        )
        .returns<{ enrollment_id: string }[]>();
      if (holds.error) throw errorOf(holds.error);
      const held = new Set((holds.data ?? []).map((h) => h.enrollment_id));
      return new Map(rows.filter((r) => !held.has(r.id)).map((r) => [r.id, r.legacy_hold_from]));
    },
  });
}

/** Nhãn chung cho các màn (Chat 00:23): có ngày cũ thì ghi ngày, không thì nói rõ chưa có ngày bắt đầu và ngày học lại. */
export function legacyHoldLabel(date: string | null, formatDate: (d: string) => string): string {
  return date
    ? `Bảo lưu (dữ liệu cũ) từ ${formatDate(date)} · chưa có ngày học lại`
    : 'Bảo lưu (dữ liệu cũ) · chưa có ngày bắt đầu và ngày học lại';
}
