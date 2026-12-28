// Gọi sớm số của Báo cáo Khối Kinh doanh (Tester 10:16, Chat 11:46 28/12): khung báo cáo gọi app.report_business ngay khi biết kỳ, quyền
// và cơ sở, song song với tải mã của màn. Trước đây chỉ màn (CompanyOverview, BranchSections) gọi, nên lệnh chỉ đi SAU khi tải xong ba tệp
// nối tiếp (khung, cổng quyền, màn): đo trên staging 28/12, lệnh đầu đi lúc 2,47 giây dù mã khung xong lúc 1,26 giây.
// Một chỗ dựng khoá và hàm gọi cho cả khung (gọi sớm) và màn (useQueries, useQuery): cùng khoá thì TanStack Query dùng lại lượt đang chạy
// hoặc số vừa về (staleTime mặc định của app), không gọi hai lần.
import { useQueryClient } from '@tanstack/react-query';
import { useEffect } from 'react';
import { rpc, useDb } from '../../lib/db';
import type { ReportContext } from './reportContext';
import { REPORT_QUERY_OPTIONS } from './reportQuery';

type Db = ReturnType<typeof useDb>;
export type ReportApiSection = 'KET_QUA' | 'TUYEN_SINH' | 'TAI_TUC' | 'LOP';
/** Bốn phần của app.report_business mà Tổng quan công ty và Chi tiết cơ sở đều gọi. */
export const REPORT_API_SECTIONS: readonly ReportApiSection[] = [
  'KET_QUA',
  'TUYEN_SINH',
  'TAI_TUC',
  'LOP',
];

/** Phần của ngữ cảnh mà khoá dùng: kỳ (từ, đến), So với, lần bấm Làm mới. */
type Base = {
  period: Pick<ReportContext['period'], 'from' | 'to'>;
  cmp: ReportContext['cmp'];
  refreshKey: number;
};

/** Khoá và hàm gọi một phần của Tầng 1 (Tổng quan công ty). */
export function t1SectionQuery<R>(db: Db, base: Base, section: ReportApiSection) {
  return {
    queryKey: ['bckd', 'T1', section, base.period.from, base.period.to, base.cmp, base.refreshKey],
    ...REPORT_QUERY_OPTIONS,
    queryFn: () =>
      rpc<R>(db, 'report_business', {
        p_tier: 'T1',
        p_section: section,
        p_from: base.period.from,
        p_to: base.period.to,
        p_cmp: base.cmp,
      }),
  };
}

/** Khoá và hàm gọi một phần của Tầng 2 (Chi tiết cơ sở) cho một cơ sở. */
export function t2SectionQuery<R>(
  db: Db,
  base: Base,
  branchId: string | undefined,
  section: ReportApiSection,
  skipImported = false,
) {
  return {
    queryKey: [
      'bc-kd',
      'T2',
      section,
      branchId,
      base.period.from,
      base.period.to,
      base.cmp,
      skipImported,
      base.refreshKey,
    ] as const,
    ...REPORT_QUERY_OPTIONS,
    queryFn: () =>
      rpc<R>(db, 'report_business', {
        p_tier: 'T2',
        p_section: section,
        p_from: base.period.from,
        p_to: base.period.to,
        p_branch: branchId,
        p_cmp: base.cmp,
        p_skip_imported: skipImported,
      }),
  };
}

/**
 * Khung gọi sớm bốn phần của màn chính đang mở. Chỉ gọi khi người dùng được xem màn đó (quyền như sidebar, Chat 11:46: không có quyền
 * thì không gọi sớm), chỉ ở Tổng quan công ty và Chi tiết cơ sở (màn bổ sung gọi hàm khác), Tầng 2 chỉ khi đã có cơ sở.
 */
export function usePrefetchReport(opts: {
  tier: ReportContext['tier'] | null;
  screen: ReportContext['screen'];
  allowed: boolean;
  base: Base;
  branchId: string | undefined;
}) {
  const db = useDb();
  const client = useQueryClient();
  const { tier, screen, allowed, base, branchId } = opts;
  const { from, to } = base.period;
  const { cmp, refreshKey } = base;
  useEffect(() => {
    if (!allowed || screen != null || tier == null) return;
    if (tier === 't2' && !branchId) return;
    const b: Base = { period: { from, to }, cmp, refreshKey };
    for (const s of REPORT_API_SECTIONS) {
      if (tier === 't1') void client.prefetchQuery(t1SectionQuery(db, b, s));
      else void client.prefetchQuery(t2SectionQuery(db, b, branchId, s));
    }
  }, [allowed, screen, tier, branchId, from, to, cmp, refreshKey, client, db]);
}
