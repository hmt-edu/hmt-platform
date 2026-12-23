// Dữ liệu màn Chi tiết cơ sở (Tầng 2, việc 14.3): mỗi phần một lần gọi app.report_business (mig 917), cohort một lần gọi
// app.report_cohort (mig 919) theo nút đang chọn. Số, trạng thái, ngưỡng đều do DB tính; màn chỉ vẽ.
import { readIntSetting } from '../../../lib/auth/api';
import { useQuery } from '@tanstack/react-query';
import { rpc, useDb } from '../../../lib/db';
import { useReport } from '../reportContext';
import { REPORT_QUERY_OPTIONS } from '../reportQuery';

export type DbStatus = 'TOT' | 'CHU_Y' | 'XAU' | null;
export type DimRow = {
  key: string | null;
  name: string | null;
  value: number;
  n?: number;
  status?: DbStatus;
};
export type StepKey = 'KHACH_MOI' | 'CO_HOI' | 'HEN_TEST' | 'DA_TEST' | 'CHOT';
export type StepCount = { step: StepKey; count: number };
export type StepRateRow = {
  step: Exclude<StepKey, 'KHACH_MOI'>;
  value: number | null;
  n: number;
  system_avg: number | null;
  status: DbStatus;
};

type Metric<V> = {
  value: V;
  cmp: V | null;
  target?: number | null;
  pace_target?: number | null;
  forecast?: number | null;
  status: DbStatus;
  n?: number | null;
  system_avg?: number | null;
  l8d_count?: number;
};

export type KetQua = {
  notes: string[];
  M01_DOANH_SO: Metric<number> & {
    parts: { new: number; renew: number; renew_out: number; paid: number };
    by_dim: { kind: DimRow[]; staff: DimRow[]; source: DimRow[]; grade: DimRow[] } | null;
    series: {
      daily: { day: string; value: number }[] | null;
      months12: {
        month: string;
        new: number;
        renew: number;
        renew_out: number;
        hs_new: number;
        target: number | null;
      }[];
    };
  };
  M02_HS_MOI: Metric<number> & { by_dim: { source: DimRow[]; staff: DimRow[] } | null };
  M03_DS_TREN_HS_MOI: Metric<number | null>;
  M04_CHIET_KHAU: Metric<number | null> & { by_dim: { staff: DimRow[] } | null };
  /** Mig 925: nhân viên × 3 mục tiêu; chưa có ở DB cũ thì không có khoá này. */
  STAFF_TARGETS?: StaffTarget[];
};

/** Một nhân viên: số đạt, mục tiêu (null: chưa đặt) và trạng thái so nhịp của HS mới, DS mới, DS tái tục (mig 925). */
export type StaffTarget = {
  key: string;
  name: string | null;
  hs: number;
  hs_target: number | null;
  hs_status: string | null;
  new: number;
  new_target: number | null;
  new_status: string | null;
  renew: number;
  renew_target: number | null;
  renew_status: string | null;
};

export type TuyenSinh = {
  notes: string[];
  /** online_count (mig 936, Q-117): số cơ hội ONLINE ở bước đầu phễu, trong cùng nhóm (không phải bước riêng). */
  M05_SO_DAT_BUOC: Metric<StepCount[]> & { imported_count: number; online_count?: number };
  M06_TI_LE_QUA_BUOC: Metric<StepRateRow[]>;
  M07_HS_DA_TEST: Metric<number> & {
    close_rate: { value: number | null; n: number; system_avg: number | null; status: DbStatus };
    by_dim: { level: DimRow[] } | null;
  };
  M08_CO_HOI_MAT: Metric<number> & {
    by_dim: { reason: (DimRow & { group: string; by_step: Record<string, number> })[] } | null;
  };
};

/**
 * Soi UX báo cáo Lô 1 (Chat 16:02 22/12): đổi cơ sở, kỳ, So với hay «Bỏ dữ liệu nạp» thì KHÔNG hiện số của lựa chọn cũ trong lúc chờ
 * (trước đây CS4 hiện số của CS1 khoảng 5 giây). Chỉ giữ số đang xem khi khoá khác ở phần ngoài `scope` (Làm mới, Xem thêm, nút loại lớp).
 * `scope`: vị trí trong queryKey phải trùng thì mới giữ.
 */
export function keepWithin(key: readonly unknown[], scope: readonly number[]) {
  return function keep<T>(
    prev: T | undefined,
    prevQuery?: { queryKey: readonly unknown[] },
  ): T | undefined {
    return prevQuery && scope.every((i) => Object.is(prevQuery.queryKey[i], key[i]))
      ? prev
      : undefined;
  };
}

export type ReportMeta = { days_total: number; days_elapsed: number; as_of: string };
export type Section<M> = { meta: ReportMeta; metrics: M };

/** Một phần của Tầng 2 cho cơ sở đang chọn; đổi Kỳ, So với, cơ sở hay bấm Làm mới thì gọi lại. */
export function useT2Section<M>(
  section: 'KET_QUA' | 'TUYEN_SINH' | 'TAI_TUC' | 'LOP',
  skipImported = false,
) {
  const supabase = useDb();
  const { period, cmp, branch, refreshKey } = useReport();
  const queryKey = [
    'bc-kd',
    'T2',
    section,
    branch?.id,
    period.from,
    period.to,
    cmp,
    skipImported,
    refreshKey,
  ] as const;
  return useQuery({
    queryKey,
    enabled: branch != null,
    // Giữ số cũ chỉ khi bấm Làm mới (refreshKey, vị trí 8); mọi khoá khác đổi thì chờ số mới.
    ...REPORT_QUERY_OPTIONS,
    placeholderData: keepWithin(queryKey, [2, 3, 4, 5, 6, 7]), // allow-number: vị trí trong queryKey
    queryFn: () =>
      rpc<Section<M>>(supabase, 'report_business', {
        p_tier: 'T2',
        p_section: section,
        p_from: period.from,
        p_to: period.to,
        p_branch: branch?.id,
        p_cmp: cmp,
        p_skip_imported: skipImported,
      }),
  });
}

export type CohortTarget = 'HEN_TEST' | 'DA_TEST' | 'CHOT';
export type CohortGrain = 'NGAY' | 'TUAN' | 'THANG';
export type CohortGroup = {
  start: string;
  n: number;
  pre: boolean;
  small: boolean;
  vals: (number | null)[];
  external_l8d: number;
};
export type CohortData = {
  meta: { groups: number; cols: number; as_of: string };
  branches: { id: string; code: string; history_start: string | null; cohorts?: CohortGroup[] }[];
};

/** Cohort chuyển đổi của cơ sở đang chọn (mig 919), một lần gọi cho một lựa chọn nút. */
export function useT2Cohort(target: CohortTarget, grain: CohortGrain) {
  const supabase = useDb();
  const { branch, refreshKey } = useReport();
  const queryKey = ['bc-kd', 'cohort', 'T2', branch?.id, target, grain, refreshKey] as const;
  return useQuery({
    queryKey,
    enabled: branch != null,
    // Đổi cơ sở thì chờ số mới; đổi nút Hẹn test / Đã test / Chốt, Ngày / Tuần / Tháng hay Làm mới thì giữ hình đang xem.
    ...REPORT_QUERY_OPTIONS,
    placeholderData: keepWithin(queryKey, [3]), // allow-number: vị trí cơ sở trong queryKey
    queryFn: () =>
      rpc<CohortData>(supabase, 'report_cohort', {
        p_tier: 'T2',
        p_target: target,
        p_grain: grain,
        p_branch: branch?.id,
      }),
  });
}

type Pack<V> = {
  value: V;
  cmp: V | null;
  status: DbStatus;
  n: number | null;
  system_avg: number | null;
  series: unknown;
};
export type DueCounts = {
  chot: number;
  lost: number;
  stopped: number;
  open_cnt: number;
  no_ticket: number;
};
export type KeyRow = { key: string; name?: string; value: number | null; n?: number };

export type TaiTuc = {
  M09_PHIEU_DEN_LUOT: Pack<number> & {
    month: string;
    this_month: DueCounts | null;
    next_month_start: string;
    next_month: DueCounts | null;
  };
  M10_TAI_TUC: Pack<number | null> & {
    by_dim: { reason?: KeyRow[]; grade?: KeyRow[]; attendance?: KeyRow[] };
    series: { month: string; value: number | null; n: number }[] | null;
  };
  M11_DS_MOI_PHIEU: Pack<number | null> & {
    series: { month: string; value: number | null; n: number }[] | null;
  };
  M12_TIEM_NANG: Pack<number> & {
    target: number | null;
    detail: {
      secured: number;
      due_open: number;
      rate: number | null;
      per_ticket: number | null;
      note: string | null;
    };
  };
};

export type Lop = {
  M13_DANG_HOC: Pack<number> & {
    start: number;
    flow: { in: Record<string, number>; out: Record<string, number> };
    series: { month: string; value: number }[] | null;
  };
  M14_TI_LE_ROI: Pack<number | null> & {
    by_dim: { reason?: KeyRow[]; grade?: KeyRow[]; tenure?: KeyRow[] };
    dropout: number | null;
  };
  M15_CHUYEN_CAN: Pack<number | null> & {
    by_dim: { class?: KeyRow[]; grade?: KeyRow[] } | null;
    series: { week: string; value: number | null; n: number }[] | null;
  };
  M16_LAP_DAY: Pack<number | null> & {
    as_of: string;
    buckets: Record<string, number>;
    by_dim: {
      class?: {
        key: string;
        class_id: string;
        value: number | null;
        students: number;
        max: number;
        bucket: string;
      }[];
    } | null;
  };
  QUY_MO_LOP: Pack<number> & {
    as_of: string;
    group_classes: number;
    private_classes: number;
    /** Học sinh đang học kèm riêng (mig 936, Q-118): em khác nhau đang học ít nhất một lớp kèm riêng. */
    private_students?: number;
    students: number;
    avg_size: number | null;
    fill_pct: number | null;
    by_dim: Record<
      string,
      {
        key: string;
        label: string;
        /** Số lớp chung (mig 936, Q-118); lớp kèm riêng ở private_classes. */
        classes: number;
        private_classes?: number;
        students: number;
        avg_size: number | null;
        fill_pct: number | null;
      }[]
    >;
  };
};

export type ClassRow = {
  id: string;
  code: string;
  grade_code: string | null;
  students: number;
  max_students: number | null;
  /** Giáo viên các khung giờ đang dùng (mig 924), nhiều người cách nhau dấu phẩy. */
  teacher_name: string | null;
  fill_pct: number | null;
  bucket: string | null;
  attend_pct: number | null;
  homework_pct: number | null;
  renew_pct: number | null;
  attend_status: DbStatus;
  renew_status: DbStatus;
  bad_count: number;
};

/** Lọc Bảng lớp theo loại lớp (mig 936, Q-118): trống là mọi lớp; NHOM lớp chung; RIENG kèm riêng. */
export type ClassKind = 'NHOM' | 'RIENG' | null;

/** Bảng lớp Tầng 2 (app.report_class_table, mig 918, lọc loại lớp mig 936): lớp yếu nhất lên đầu, phân trang ở DB. */
export function useClassTable(limit: number, kind: ClassKind = null) {
  const supabase = useDb();
  const { branch, refreshKey } = useReport();
  const queryKey = ['bc-kd', 'class-table', branch?.id, limit, kind, refreshKey] as const;
  return useQuery({
    queryKey,
    enabled: branch != null,
    // Đổi cơ sở thì chờ số mới; Xem thêm, nút loại lớp hay Làm mới thì giữ bảng đang xem.
    ...REPORT_QUERY_OPTIONS,
    placeholderData: keepWithin(queryKey, [2]), // allow-number: vị trí cơ sở trong queryKey
    queryFn: () =>
      rpc<{ total: number; row_total?: number; rows: ClassRow[] }>(supabase, 'report_class_table', {
        p_branch: branch?.id,
        p_limit: limit,
        p_offset: 0,
        p_class_kind: kind,
      }),
  });
}

/** Số ngày chuyên cần của Bảng lớp (tham số bc_attend_window_days, có ghi đè theo cơ sở), để tiêu đề bảng ghi đúng «N ngày gần nhất». */
export function useAttendWindowDays() {
  const supabase = useDb();
  const { branch } = useReport();
  return useQuery({
    queryKey: ['bc-kd', 'attend-window', branch?.id],
    enabled: branch != null,
    staleTime: Infinity,
    queryFn: () => readIntSetting(supabase, 'bc_attend_window_days', branch?.id),
  });
}

/** Số tháng lịch sử của «Tái tục tiềm năng» (tham số bc_potential_months, giá trị chung: hàm bckd_e_potential đọc không theo cơ sở),
 *  để chân khối ghi đúng «N tháng trước» khi mượn tỉ lệ của toàn hệ thống. */
export function usePotentialMonths() {
  const supabase = useDb();
  return useQuery({
    queryKey: ['bc-kd', 'potential-months'],
    staleTime: Infinity,
    queryFn: () => readIntSetting(supabase, 'bc_potential_months'),
  });
}

/** Ngưỡng lớp vắng, lớp đông của cơ sở (tham số bc_fill_low_pct, bc_fill_high_pct, có ghi đè theo cơ sở), cho vạch của dải lớp. */
export function useFillThresholds() {
  const supabase = useDb();
  const { branch } = useReport();
  return useQuery({
    queryKey: ['bc-kd', 'fill-thresholds', branch?.id],
    enabled: branch != null,
    staleTime: Infinity,
    queryFn: async () => {
      const [low, high] = await Promise.all([
        readIntSetting(supabase, 'bc_fill_low_pct', branch?.id),
        readIntSetting(supabase, 'bc_fill_high_pct', branch?.id),
      ]);
      return { low, high };
    },
  });
}
