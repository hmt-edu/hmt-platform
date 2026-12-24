// Số của màn «Tái tục, xem trước T+2»: một lần gọi app.report_renew_preview (mig 1088) cho cơ sở và ngày cuối kỳ đang chọn.
import { useQuery } from '@tanstack/react-query';
import { rpc, useDb } from '../../../../lib/db';
import { useReport } from '../../reportContext';
import { REPORT_QUERY_OPTIONS } from '../../reportQuery';
import { keepWithin } from '../../t2/useT2Data';
import type { RenewPreview } from './renewPreview';

export function useRenewPreview() {
  const supabase = useDb();
  const { period, branch, refreshKey } = useReport();
  const queryKey = ['bc-kd', 'renew-preview', branch?.id, period.to, refreshKey] as const;
  return useQuery({
    queryKey,
    enabled: branch != null,
    ...REPORT_QUERY_OPTIONS,
    // Đổi cơ sở hay kỳ thì chờ số mới; bấm Làm mới thì giữ hình đang xem.
    placeholderData: keepWithin(queryKey, [2, 3]), // allow-number: vị trí cơ sở, kỳ trong queryKey
    queryFn: () =>
      rpc<RenewPreview>(supabase, 'report_renew_preview', {
        p_branch: branch?.id,
        p_to: period.to,
      }),
  });
}
