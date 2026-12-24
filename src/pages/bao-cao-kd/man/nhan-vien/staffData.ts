// Dữ liệu màn «So sánh nhân viên» (BC-5): một lần gọi app.report_staff_compare (mig 1089) cho kỳ đang chọn, toàn công ty (t1)
// hoặc cơ sở đang chọn (t2). Số, mục tiêu, trạng thái đều do DB tính; màn chỉ vẽ.
import { useQuery } from '@tanstack/react-query';
import { rpc, useDb } from '../../../../lib/db';
import { useReport } from '../../reportContext';
import { REPORT_QUERY_OPTIONS } from '../../reportQuery';
import { keepWithin, type DbStatus } from '../../t2/useT2Data';

/** Một dòng: nhân viên (key, name) hoặc dòng tổng (key, name null). Tiền đồng; tỉ lệ %. Mục tiêu null là chưa đặt. */
export type StaffCompareRow = {
  key: string | null;
  name: string | null;
  hs: number;
  hs_target: number | null;
  new: number;
  new_target: number | null;
  renew: number;
  renew_target: number | null;
  rate: number | null;
  rate_due: number;
  rate_chot: number;
  rate_target: number | null;
  tested: number;
  closed: number;
  open: number;
  hs_status: DbStatus;
  new_status: DbStatus;
  renew_status: DbStatus;
  rate_status: DbStatus;
};

export type StaffCompare = {
  meta: {
    tier: string;
    from: string;
    to: string;
    days_total: number;
    days_elapsed: number;
    as_of: string;
  };
  staff: StaffCompareRow[];
  total: StaffCompareRow;
};

export function useStaffCompare() {
  const supabase = useDb();
  const { tier, period, branch, refreshKey } = useReport();
  const branchId = tier === 't2' ? (branch?.id ?? null) : null;
  const queryKey = ['bc-kd', 'staff', tier, branchId, period.from, period.to, refreshKey] as const;
  return useQuery({
    queryKey,
    // Chi tiết cơ sở cần một cơ sở; Tổng quan công ty không cần.
    enabled: tier === 't1' || branchId != null,
    ...REPORT_QUERY_OPTIONS,
    // Giữ số cũ chỉ khi bấm Làm mới (refreshKey, vị trí cuối).
    placeholderData: keepWithin(queryKey, [2, 3, 4, 5]), // allow-number: vị trí trong queryKey
    queryFn: () =>
      rpc<StaffCompare>(supabase, 'report_staff_compare', {
        p_tier: tier === 't1' ? 'T1' : 'T2',
        p_from: period.from,
        p_to: period.to,
        p_branch: branchId,
      }),
  });
}
