// Số liệu màn Tổng quan công ty (BC-11, Tầng 1): bốn lần gọi app.report_business (mig 917, 918), một lần app.report_cohort (mig 919),
// tham số ngưỡng (app.get_settings_numeric, một lần gọi, mig 1119) và tên danh mục. Hàm ở đây chỉ đọc và đổi khuôn; mọi tỉ lệ, trạng thái tính ở DB.
import { useQueries, useQuery } from '@tanstack/react-query';
import { useEffect } from 'react';
import { rpc, useDb } from '../../../lib/db';
import { statusOf, type Status } from '../charts/format';
import type { ReportBranch } from '../reportContext';
import { useReport } from '../reportContext';
import { REPORT_QUERY_OPTIONS } from '../reportQuery';
import { monthShort, shiftMonth, type Compare, type MonthKey } from '../reportNav';

export type Num = number | null;
/** Một dòng theo cơ sở của một chỉ số (khuôn chung mig 917). */
export type BranchRow = { branch_id: string } & Record<string, unknown>;
export type Metric = {
  value?: unknown;
  cmp?: Num;
  target?: Num;
  pace_target?: Num;
  status?: string | null;
  n?: Num;
  by_branch?: BranchRow[] | null;
  series?: unknown;
} & Record<string, unknown>;
export type SectionResult = {
  meta: { as_of: string; days_total: number; days_elapsed: number; notes: string[] };
  metrics: Record<string, Metric | undefined>;
};

export const API_SECTIONS = ['KET_QUA', 'TUYEN_SINH', 'TAI_TUC', 'LOP'] as const;
export type ApiSection = (typeof API_SECTIONS)[number];

/** Tham số ngưỡng của báo cáo (nhóm «Báo cáo»), chỉ để vẽ vạch và chữ; trạng thái tốt/xấu vẫn do DB tính. */
export const THRESHOLD_KEYS = [
  'bc_discount_gap_pp',
  'bc_renew_bad_pct',
  'bc_dropout_bad_pct',
  'bc_attend_good_pct',
  'bc_attend_bad_pct',
  'bc_min_sample',
  'bc_fill_low_pct',
  'bc_fill_high_pct',
  'bc_avg_bad_pp',
  'bc_avg_warn_pp',
] as const;
export type Thresholds = Partial<Record<(typeof THRESHOLD_KEYS)[number], number>>;

export type CohortGrain = 'NGAY' | 'TUAN' | 'THANG';
export type CohortTarget = 'CHOT' | 'DA_TEST' | 'HEN_TEST';
export type CohortResult = {
  meta: { cols: number; groups: number };
  branches: { id: string; code: string; history_start?: string | null; average: Num[] | null }[];
};

/** Ngày sớm nhất có lịch sử giai đoạn (đổi giai đoạn trên hệ thống) trong các cơ sở; chưa cơ sở nào có thì null. Ngày dạng yyyy-mm-dd so sánh được bằng chữ. */
export function earliestHistory(branches: CohortResult['branches'] | undefined): string | null {
  const days = (branches ?? []).flatMap((b) => (b.history_start ? [b.history_start] : []));
  return days.length > 0 ? days.reduce((a, c) => (c < a ? c : a)) : null;
}

/** Số kiểu numeric của Postgres có thể về dạng chuỗi; null và chữ không phải số thành null. */
export function num(v: unknown): Num {
  if (v == null || v === '') return null;
  const n = typeof v === 'number' ? v : Number(v);
  return Number.isFinite(n) ? n : null;
}

/** Phần trăm của DB (một chữ số lẻ, 0..100) sang tỉ lệ 0..1 cho bộ định dạng. */
export const ratio = (pct: unknown): Num => {
  const n = num(pct);
  return n == null ? null : n / 100; // allow-number: đơn vị phần trăm
};

export const st = (s: unknown): Status | null => statusOf(typeof s === 'string' ? s : null);

/** Dòng theo cơ sở ghép với cơ sở của khung (màu, mã, tên), đúng thứ tự cơ sở của khung; cơ sở không có dòng thì bỏ. */
export function joinBranches(
  rows: BranchRow[] | null | undefined,
  branches: ReportBranch[],
): { b: ReportBranch; r: BranchRow }[] {
  const by = new Map((rows ?? []).map((r) => [r.branch_id, r]));
  return branches.flatMap((b) => {
    const r = by.get(b.id);
    return r ? [{ b, r }] : [];
  });
}

/** Cơ sở có giá trị nhỏ nhất (hoặc lớn nhất khi `highest`) trong số dòng có số; không có thì null. */
export function pick<T>(items: T[], f: (x: T) => Num, highest = false): T | null {
  let best: T | null = null;
  let bv = 0;
  for (const x of items) {
    const v = f(x);
    if (v == null) continue;
    if (best == null || (highest ? v > bv : v < bv)) {
      best = x;
      bv = v;
    }
  }
  return best;
}

/** Gộp chỉ số của nhiều phần API cho một phần màn (Tái tục & quy mô vẽ M13–M15, mà 918 trả trong phần LOP). */
export function mergeMetrics(
  list: (SectionResult['metrics'] | undefined)[],
): SectionResult['metrics'] {
  return Object.assign({}, ...list) as SectionResult['metrics'];
}

/** Tỉ lệ đạt mục tiêu: không có mục tiêu thì null. */
export const reach = (value: Num, target: Num): Num =>
  value == null || !target ? null : value / target;

/** Tải bốn phần của Tầng 1, báo khung đang tải và thời điểm số liệu. */
export function useT1Sections() {
  const supabase = useDb();
  const { period, cmp, refreshKey, setBusy } = useReport();
  const results = useQueries({
    queries: API_SECTIONS.map((s) => ({
      queryKey: ['bckd', 'T1', s, period.from, period.to, cmp, refreshKey],
      ...REPORT_QUERY_OPTIONS,
      queryFn: () =>
        rpc<SectionResult>(supabase, 'report_business', {
          p_tier: 'T1',
          p_section: s,
          p_from: period.from,
          p_to: period.to,
          p_cmp: cmp,
        }),
    })),
  });
  const loading = results.some((r) => r.isPending);
  useEffect(() => setBusy(loading), [loading, setBusy]);
  useEffect(() => () => setBusy(false), [setBusy]);
  const by = Object.fromEntries(API_SECTIONS.map((s, i) => [s, results[i]])) as Record<
    ApiSection,
    (typeof results)[number]
  >;
  return { by, loading, retry: () => results.forEach((r) => void r.refetch()) };
}

/** Đổi kết quả app.get_settings_numeric ({khoá: số}) sang ngưỡng; khoá thiếu hoặc không phải số thì bỏ (không vẽ vạch). */
export function toThresholds(data: Record<string, unknown> | null | undefined): Thresholds {
  const out: Thresholds = {};
  for (const k of THRESHOLD_KEYS) {
    const v = num(data?.[k]);
    if (v != null) out[k] = v;
  }
  return out;
}

/**
 * Tham số ngưỡng (giá trị chung) trong MỘT lần gọi app.get_settings_numeric (mig 1119, Chat 10:08 26/12: trước đây 10 lần gọi riêng
 * làm màn chậm); lỗi thì bỏ vạch, không chặn màn.
 */
export function useThresholds(): Thresholds {
  const supabase = useDb();
  const q = useQuery({
    queryKey: ['setting-num-bc', ...THRESHOLD_KEYS],
    staleTime: 300_000, // allow-number: thời gian giữ bộ nhớ đệm giao diện, không phải số nghiệp vụ
    queryFn: () =>
      rpc<Record<string, unknown>>(supabase, 'get_settings_numeric', {
        p_keys: [...THRESHOLD_KEYS],
      }),
  });
  return toThresholds(q.data);
}

/** Đường trung bình cohort theo cơ sở (Tầng 1). */
export function useCohort(target: CohortTarget, grain: CohortGrain) {
  const supabase = useDb();
  const { refreshKey } = useReport();
  return useQuery({
    queryKey: ['bckd-cohort', 'T1', target, grain, refreshKey],
    ...REPORT_QUERY_OPTIONS,
    queryFn: () =>
      rpc<CohortResult>(supabase, 'report_cohort', {
        p_tier: 'T1',
        p_target: target,
        p_grain: grain,
      }),
  });
}

/** Tên mục danh mục (giai đoạn, giai đoạn con) để ghi nhãn học lực và nhóm lý do mất. */
export function useCatalogNames() {
  const supabase = useDb();
  return useQuery({
    queryKey: ['bckd-catalog-names'],
    staleTime: 300_000, // allow-number: thời gian giữ bộ nhớ đệm giao diện, không phải số nghiệp vụ
    queryFn: async (): Promise<{ catalog_code: string; code: string; name: string }[]> => {
      const { data, error } = await supabase
        .schema('app')
        .from('catalog_item')
        .select('catalog_code, code, name, sort_order')
        .in('catalog_code', ['OPP_STAGE', 'OPP_SUBSTAGE'])
        .order('sort_order');
      if (error) throw error;
      return data ?? [];
    },
  });
}

/** Một hàng của bảng lý do mất: tỉ lệ trên số mất của từng cơ sở (cùng thứ tự `rows`) và của hệ thống. */
export type LossLine = { key: string; label: string; sys: number; by: number[] };

/**
 * Bảng cơ hội mất theo lý do như bản mẫu: `top` lý do nhiều nhất toàn hệ thống, phần còn lại (kể cả lý do không có tên trong danh mục)
 * gộp vào «Lý do khác». `topOf[i]`: lý do nhiều nhất của cơ sở thứ i (để viết câu «riêng CSx vì …»).
 */
export function lossTable(
  rows: { total: number; reasons: Record<string, unknown> }[],
  names: Record<string, string>,
  top: number,
): { all: number; lines: LossLine[]; topOf: (string | null)[] } {
  const tot = new Map<string, number>();
  for (const r of rows)
    for (const [k, v] of Object.entries(r.reasons)) tot.set(k, (tot.get(k) ?? 0) + (num(v) ?? 0));
  const all = [...tot.values()].reduce((a, v) => a + v, 0);
  const named = [...tot.entries()].filter(([k]) => names[k]).sort((a, b) => b[1] - a[1]);
  const keep = named.slice(0, top).map(([k]) => k);
  const share = (r: (typeof rows)[number], keys: (k: string) => boolean) =>
    r.total
      ? Object.entries(r.reasons).reduce((a, [k, v]) => a + (keys(k) ? (num(v) ?? 0) : 0), 0) /
        r.total
      : 0;
  const lines: LossLine[] = keep.map((k) => ({
    key: k,
    label: names[k] ?? k,
    sys: all ? (tot.get(k) ?? 0) / all : 0,
    by: rows.map((r) => share(r, (x) => x === k)),
  }));
  const rest = all - keep.reduce((a, k) => a + (tot.get(k) ?? 0), 0);
  if (rest > 0)
    lines.push({
      key: '',
      label: 'Lý do khác',
      sys: all ? rest / all : 0,
      by: rows.map((r) => share(r, (x) => !keep.includes(x))),
    });
  const topOf = rows.map((r) => {
    const best = Object.entries(r.reasons)
      .filter(([k]) => names[k])
      .sort((a, b) => (num(b[1]) ?? 0) - (num(a[1]) ?? 0))[0];
    return best ? best[0] : null;
  });
  return { all, lines, topOf };
}

/** Chữ sau pill thay đổi ở ô KPI: so tháng trước (cùng kỳ nếu tháng chưa hết) hoặc cùng tháng năm trước. */
export function cmpLabelOf(cmp: Compare, partial: boolean, month: MonthKey): string {
  if (cmp === 'yoy') return `so ${monthShort(month)} năm trước`;
  const prev = monthShort(shiftMonth(month, 1)); // shiftMonth lùi n tháng
  return partial ? `so cùng kỳ ${prev}` : `so ${prev}`;
}

/** Tỉ lệ chốt sau test (M06 bước CHOT) và tỉ lệ tái tục (M10_TAI_TUC) của một cơ sở, dạng 0..1, cho câu tóm tắt đầu trang. */
export function branchRates(
  m: SectionResult['metrics'],
  id: string,
): { close: number | null; renew: number | null } {
  const steps = (m.M06_TI_LE_QUA_BUOC?.by_branch?.find((r) => r.branch_id === id)?.value ?? []) as {
    step: string;
    value: unknown;
  }[];
  return {
    close: ratio(steps.find((x) => x.step === 'CHOT')?.value),
    renew: ratio(m.M10_TAI_TUC?.by_branch?.find((r) => r.branch_id === id)?.value),
  };
}

/** Màn Cấu hình › Mục tiêu tháng (CH-10): lối «Nhập mục tiêu» của khối chưa có mục tiêu. */
export const TARGET_SLUG = 'cau-hinh/muc-tieu-thang';

/** Có ít nhất một cơ sở đã nhập mục tiêu. */
export const hasTarget = (rows: { target: number | null }[]) => rows.some((x) => x.target != null);

/**
 * Chú thích dưới thanh tiến độ: chỉ gọi tên các vạch đang vẽ, đúng chữ ghi ở vạch (Soi UX báo cáo Lô 3, dòng 6: chú
 * thích «Vạch xám: trung bình hệ thống» trong khi vạch xám đang vẽ là «Mục tiêu»).
 */
export function progressFoot(pace: number, withAvg: boolean): string {
  return [
    'Vạch «Mục tiêu»: đạt đủ mục tiêu',
    pace < 1 ? 'vạch «Nhịp hôm nay»: phần mục tiêu lẽ ra đạt tới hôm nay' : null,
    withAvg ? 'vạch «TB hệ thống»: cả công ty' : null,
  ]
    .filter(Boolean)
    .join(' · ');
}

/**
 * Chữ «Số lớp cần chú ý» theo cơ sở (mig 970, Soi UX báo cáo Lô 2 dòng 3): «x/12 lớp chung · y/z kèm riêng», cùng mẫu số với «Quy mô lớp».
 * Phần kèm riêng chỉ ghi khi cơ sở có lớp kèm riêng.
 */
export function weakClassText(x: {
  groupBad: number;
  groupTotal: number;
  privateBad: number;
  privateTotal: number;
}): string {
  const n = (v: number) => Math.round(v).toLocaleString('vi-VN');
  return `${n(x.groupBad)}/${n(x.groupTotal)} lớp chung${x.privateTotal > 0 ? ` · ${n(x.privateBad)}/${n(x.privateTotal)} kèm riêng` : ''}`;
}
