// Dữ liệu hai phần «Tái tục & quy mô» và «Lớp» của Tổng quan công ty (Tầng 1, việc 14.2 phần Code A).
// Mỗi phần một lần gọi app.report_business (T1, TAI_TUC | LOP, mig 918). Số, trạng thái đều do DB tính; màn chỉ vẽ.
import { keepPreviousData, useQuery } from '@tanstack/react-query';
import { rpc, useDb } from '../../../lib/db';
import { useReport } from '../reportContext';

export type DbStatus = 'TOT' | 'CHU_Y' | 'XAU' | null;

/** Một dòng by_branch chung: mỗi chỉ số thêm trường riêng. */
type ByBranch<X = object> = { branch_id: string } & X;

type Metric<V, B> = {
  value: V;
  cmp: V | null;
  status: DbStatus;
  n: number | null;
  by_branch: ByBranch<B>[];
};

/** Năm cột của phiếu đến lượt trong một tháng (bckd_e_due). */
export type DueCounts = {
  chot: number;
  lost: number;
  stopped: number;
  open_cnt: number;
  no_ticket: number;
};

export type MonthPoint = { month: string; value: number | null; n?: number };

export type TaiTuc = {
  M09_PHIEU_DEN_LUOT: Metric<
    number,
    { this_month: DueCounts | null; next_month: DueCounts | null }
  >;
  M10_TAI_TUC: Metric<
    number | null,
    { value: number | null; n: number; cmp: number | null; status: DbStatus }
  > & { series: MonthPoint[] | null };
  M11_DS_MOI_PHIEU: Metric<
    number | null,
    { value: number | null; n: number | null; cmp: number | null }
  >;
  M12_TIEM_NANG: Metric<
    number,
    { value: number; target: number | null; due_open: number; secured: number; note: string | null }
  > & { target: number | null };
};

export type FillCounts = { VANG: number; VUA: number; DAY: number; CHUA_DAT: number };

export type ScaleDim = 'branch' | 'grade' | 'subject' | 'ctype' | 'level' | 'mode';
export type ScaleRow = {
  key: string;
  label: string;
  classes: number;
  students: number;
  avg_size: number | null;
  fill_pct: number | null;
};

export type Lop = {
  M13_DANG_HOC: Metric<number, { value: number; start: number; in: number; out: number }> & {
    series: MonthPoint[] | null;
    start: number;
  };
  M14_TI_LE_ROI: Metric<
    number | null,
    { value: number | null; n: number | null; dropout: number | null; status: DbStatus }
  >;
  M15_CHUYEN_CAN: Metric<number | null, { value: number | null; n: number; status: DbStatus }> & {
    series: { week: string; value: number | null; n: number }[] | null;
  };
  M16_LAP_DAY: Metric<number | null, { value: number | null } & FillCounts> & {
    buckets: Partial<FillCounts>;
  };
  QUY_MO_LOP: {
    value: number;
    group_classes: number;
    private_classes: number;
    students: number;
    avg_size: number | null;
    fill_pct: number | null;
    by_dim: Partial<Record<ScaleDim, ScaleRow[]>>;
  };
};

export type T1Section<M> = {
  meta: { days_total: number; days_elapsed: number; as_of: string };
  metrics: M;
};

/** Một phần của Tầng 1 (mọi cơ sở trong phạm vi); đổi Kỳ, So với hay bấm Làm mới thì gọi lại. */
export function useT1Section<M>(section: 'TAI_TUC' | 'LOP') {
  const supabase = useDb();
  const { period, cmp, refreshKey } = useReport();
  return useQuery({
    queryKey: ['bc-kd', 'T1', section, period.from, period.to, cmp, refreshKey],
    placeholderData: keepPreviousData,
    queryFn: () =>
      rpc<T1Section<M>>(supabase, 'report_business', {
        p_tier: 'T1',
        p_section: section,
        p_from: period.from,
        p_to: period.to,
        p_branch: null,
        p_cmp: cmp,
        p_skip_imported: false,
      }),
  });
}

/** Hai lần gọi của hai phần (TAI_TUC, LOP); busy để trang báo đang tải. Ba thẻ Rời lớp, Đang học, Chuyên cần của phần Tái tục lấy số LOP. */
export function useTaiTucLopT1() {
  const tt = useT1Section<TaiTuc>('TAI_TUC');
  const lop = useT1Section<Lop>('LOP');
  return { tt, lop, busy: tt.isFetching || lop.isFetching };
}
