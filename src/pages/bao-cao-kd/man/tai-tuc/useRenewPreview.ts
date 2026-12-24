// Số của màn «Tái tục, xem trước T+2»: một lần gọi app.report_renew_preview (mig 1088) cho loại báo cáo, cơ sở và ngày cuối kỳ đang chọn.
// Tổng quan công ty (t1): mọi cơ sở trong phạm vi, cộng dồn; Chi tiết cơ sở (t2): cơ sở đang chọn.
import { useQuery } from '@tanstack/react-query';
import { rpc, useDb } from '../../../../lib/db';
import { useReport } from '../../reportContext';
import { REPORT_QUERY_OPTIONS } from '../../reportQuery';
import { keepWithin } from '../../t2/useT2Data';
import type { RenewPreview } from './renewPreview';

export function useRenewPreview() {
  const supabase = useDb();
  const { tier, period, branch, refreshKey } = useReport();
  const branchId = tier === 't1' ? null : (branch?.id ?? null);
  const queryKey = ['bc-kd', 'renew-preview', tier, branchId, period.to, refreshKey] as const;
  return useQuery({
    queryKey,
    enabled: tier === 't1' || branchId != null,
    ...REPORT_QUERY_OPTIONS,
    // Đổi cơ sở hay kỳ thì chờ số mới; bấm Làm mới thì giữ hình đang xem.
    placeholderData: keepWithin(queryKey, [2, 3, 4]), // allow-number: vị trí loại báo cáo, cơ sở, kỳ trong queryKey
    queryFn: () =>
      rpc<RenewPreview>(supabase, 'report_renew_preview', {
        p_tier: tier === 't1' ? 'T1' : 'T2',
        p_branch: branchId,
        p_to: period.to,
      }),
  });
}
