// Dữ liệu màn «Doanh số, HS mới» (BC-7, BC-8): một lần gọi app.report_sales_breakdown (mig 1076) cho cơ sở và kỳ đang chọn.
// Số, nhóm «Chưa ghi», tổng đều do DB tính; màn chỉ vẽ.
import { useQuery } from '@tanstack/react-query';
import { rpc, useDb } from '../../../../lib/db';
import { useReport } from '../../reportContext';
import { REPORT_QUERY_OPTIONS } from '../../reportQuery';
import { keepWithin } from '../../t2/useT2Data';

export type SaleDimKey = 'source' | 'channel' | 'campaign' | 'staff' | 'grade' | 'kind';

/** Một nhóm của một chiều (key null, unset true là nhóm «Chưa ghi»). */
export type SaleDimRow = {
  key: string | null;
  name: string | null;
  unset: boolean;
  new: number;
  renew: number;
  renew_out: number;
  hs: number;
  cmp_new: number;
  cmp_renew: number;
  cmp_renew_out: number;
  cmp_hs: number;
};

export type SaleTotals = Omit<SaleDimRow, 'key' | 'name' | 'unset'>;

export type SourceClose = {
  key: string | null;
  name: string | null;
  unset: boolean;
  opps: number;
  closed: number;
};
export type SourceMonth = {
  month: string;
  items: { key: string | null; unset: boolean; value: number }[];
};
export type StaffTest = { key: string; name: string | null; tested: number; hs: number };
export type StaffOpen = { key: string; name: string | null; open: number };

export type SalesBreakdown = {
  meta: {
    tier: string;
    from: string;
    to: string;
    cmp_from: string;
    cmp_to: string;
    as_of: string;
    branches: string[];
  };
  totals: SaleTotals;
  dims: Record<SaleDimKey, SaleDimRow[]>;
  source_close: SourceClose[];
  source_months: SourceMonth[];
  staff_test: StaffTest[];
  staff_open: StaffOpen[];
};

/** Doanh số và HS mới theo chiều của cơ sở đang chọn; đổi Kỳ, So với, cơ sở hay bấm Làm mới thì gọi lại. */
export function useSalesBreakdown() {
  const supabase = useDb();
  const { period, cmp, branch, refreshKey } = useReport();
  const queryKey = ['bc-kd', 'sales', branch?.id, period.from, period.to, cmp, refreshKey] as const;
  return useQuery({
    queryKey,
    enabled: branch != null,
    ...REPORT_QUERY_OPTIONS,
    // Giữ số cũ chỉ khi bấm Làm mới (refreshKey, vị trí cuối); đổi cơ sở, kỳ, so sánh thì chờ số mới.
    placeholderData: keepWithin(queryKey, [2, 3, 4, 5]), // allow-number: vị trí trong queryKey
    queryFn: () =>
      rpc<SalesBreakdown>(supabase, 'report_sales_breakdown', {
        p_tier: 'T2',
        p_from: period.from,
        p_to: period.to,
        p_branch: branch?.id ?? null,
        p_cmp: cmp,
      }),
  });
}
