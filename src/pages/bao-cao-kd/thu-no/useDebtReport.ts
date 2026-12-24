// Dữ liệu màn Thu nợ (BC-1): một lần gọi app.report_debt (mig 1077). Số, nhóm tuổi nợ, mốc ngày đều do DB tính; màn chỉ vẽ.
import { useQuery } from '@tanstack/react-query';
import { rpc, useDb } from '../../../lib/db';
import { useReport } from '../reportContext';
import { REPORT_QUERY_OPTIONS } from '../reportQuery';
import { keepWithin } from '../t2/useT2Data';

/** Bốn nhóm tuổi nợ theo thứ tự hiện (app.report_debt, luật N2). */
export const DEBT_BANDS = ['CHUA_DEN_HAN', 'MOC_1', 'MOC_2', 'TREN_MOC_2'] as const;
export type DebtBand = (typeof DEBT_BANDS)[number];

export type DebtStaff = {
  staff_id: string | null;
  staff_name: string | null;
  owed: number;
  bands: Record<DebtBand, number | null>;
};

export type DebtOverdue = {
  order_id: string;
  order_code: string;
  seq: number;
  owed: number;
  overdue_days: number;
  staff_name: string | null;
  student_code: string | null;
  grade: number | null;
};

export type DebtReport = {
  meta: {
    tier: 'T1' | 'T2';
    as_of: string;
    month: string;
    prev_month: string;
    band_1_days: number;
    band_2_days: number;
    branches: { id: string; code: string; name: string }[];
  };
  totals: {
    owed: number;
    owed_students: number;
    overdue: number;
    collected: number;
    collected_students: number;
    collected_prev: number;
    ontime_rate: number | null;
    ontime_rate_prev: number | null;
  };
  aging: { band: DebtBand; owed: number }[];
  by_staff: DebtStaff[];
  by_branch: {
    branch_id: string;
    code: string;
    name: string;
    owed: number;
    overdue: number;
    collected: number;
  }[];
  collected_months: { month: string; amount: number }[];
  top_overdue: DebtOverdue[];
};

/** Số màn Thu nợ theo loại báo cáo, cơ sở (Chi tiết cơ sở) và tháng đang chọn. */
export function useDebtReport() {
  const supabase = useDb();
  const { tier, branch, month, refreshKey } = useReport();
  const queryKey = ['bc-kd', 'thu-no', tier, branch?.id, month, refreshKey] as const;
  return useQuery({
    queryKey,
    enabled: tier === 't1' || branch != null,
    ...REPORT_QUERY_OPTIONS,
    // Giữ số cũ chỉ khi bấm Làm mới (refreshKey, vị trí 5).
    placeholderData: keepWithin(queryKey, [2, 3, 4]), // allow-number: vị trí trong queryKey
    queryFn: () =>
      rpc<DebtReport>(supabase, 'report_debt', {
        p_tier: tier === 't1' ? 'T1' : 'T2',
        p_branch: tier === 't1' ? null : branch?.id,
        p_month: `${month}-01`,
      }),
  });
}
