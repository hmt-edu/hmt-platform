// Màn Tổng quan công ty (BC-11, Tầng 1, việc 14.2): bốn phần theo bản mẫu design/hmt-canvas-baocao/Dashboard-HMT-ban-mau.html (renderT1).
// Số lấy từ app.report_business (917, 918) và app.report_cohort (919); màn chỉ chọn cơ sở yếu nhất để viết câu kết luận và vẽ.
import { useState, type ReactNode } from 'react';
import { errorOf } from '../../../lib/db';
import { Link } from 'react-router';
import { CRM_MENU, checkRoute } from '../../../nav/crmMenu';
import { useAccess } from '../../../nav/AccessContext';
import { formatDate } from '../../../lib/format';
import {
  ProgressChart,
  HBarsChart,
  Stack100Chart,
  StackColsChart,
  type HBarRow,
} from '../charts/bars';
import { Dot } from '../charts/core';
import { csColor, fD, fMoney, fN, fP, mix, toTrieu, type Status } from '../charts/format';
import { LinesChart } from '../charts/lines';
import {
  DataChip,
  DeltaPill,
  KpiStrip,
  Legend,
  Seg,
  ChartCard,
  type Kpi,
  type PaceLagItem,
} from '../charts/parts';
import { EmptyNote, ErrorCard } from '../ReportState';
import { FunnelChart, SmallMultiples12 } from '../charts/shapes';
import { IcGrowth, IcMoney, IcRenew, IcSpark, IcStudent } from '../icons';
import { ReportSection } from '../ReportPages';
import { levelShort } from '../t2/t2Logic';
import { branchLabel, useReport, type ReportBranch } from '../reportContext';
import { monthLabel, monthShort, shiftMonth, type SectionKey } from '../reportNav';
import {
  branchRates,
  cmpLabelOf,
  earliestHistory,
  hasTarget,
  weakClassText,
  joinBranches,
  lossTable,
  mergeMetrics,
  num,
  pick,
  progressFoot,
  ratio,
  reach,
  st,
  TARGET_SLUG,
  useCatalogNames,
  useCohort,
  useT1Sections,
  useThresholds,
  type ApiSection,
  type CohortGrain,
  type CohortTarget,
  type Metric,
  type SectionResult,
  type Thresholds,
} from './data';

export type Ctx = { branches: ReportBranch[]; pace: number; th: Thresholds; cmpLabel: string };

const API_OF: Record<SectionKey, ApiSection> = {
  ketqua: 'KET_QUA',
  tuyensinh: 'TUYEN_SINH',
  taituc: 'TAI_TUC',
  lop: 'LOP',
};

export function CompanyOverview() {
  const { period, month, branches, cmp } = useReport();
  const { by, retry } = useT1Sections();
  const th = useThresholds();
  const ctx: Ctx = {
    branches,
    pace: period.pace,
    th,
    cmpLabel: cmpLabelOf(cmp, period.partial, month),
  };
  const kq = by.KET_QUA.data?.metrics;
  const active = num(by.LOP.data?.metrics.M13_DANG_HOC?.value);
  const classes = num(by.LOP.data?.metrics.QUY_MO_LOP?.value);
  /** Thân một phần; `also`: phần API khác cần thêm (Tái tục & quy mô vẽ M13–M15, mà 918 trả trong phần LOP). */
  const body = (
    k: SectionKey,
    render: (m: SectionResult['metrics']) => ReactNode,
    also?: ApiSection,
  ) => {
    const qs = [by[API_OF[k]], ...(also ? [by[also]] : [])];
    if (qs.some((q) => q.isPending)) return <StateCard text="Đang tải số liệu…" />;
    const bad = qs.find((q) => q.isError);
    if (bad) return <ErrorCard onRetry={retry} />;
    return render(mergeMetrics(qs.map((q) => q.data?.metrics)));
  };
  return (
    <>
      <div className="ph">
        <div>
          <h1>Tổng quan công ty</h1>
          <div className="meta">
            {monthLabel(month)}
            {` · ${branches.length} cơ sở`}
            {active != null ? ` · ${fN(active)} học sinh đang học` : ''}
            {/* Soi UX BC vòng hai (dòng 7): số ở đầu trang là lớp chung (kèm riêng đếm riêng ở phần Lớp). */}
            {classes != null ? ` · ${fN(classes)} lớp chung` : ''}
          </div>
        </div>
      </div>
      {kq && (
        <Summary
          m={mergeMetrics([
            kq,
            by.TUYEN_SINH.data?.metrics,
            by.TAI_TUC.data?.metrics,
            by.LOP.data?.metrics,
          ])}
          ctx={ctx}
          month={month}
        />
      )}
      <ReportSection
        tier="t1"
        k="ketqua"
        hint="Rê chuột vào một cơ sở để làm nổi trên mọi biểu đồ · bấm để mở chi tiết"
      >
        {body('ketqua', (m) => (
          <KetQua m={m} ctx={ctx} />
        ))}
      </ReportSection>
      <ReportSection tier="t1" k="tuyensinh">
        {body('tuyensinh', (m) => (
          <TuyenSinh m={m} ctx={ctx} />
        ))}
      </ReportSection>
      <ReportSection tier="t1" k="taituc">
        {body(
          'taituc',
          (m) => (
            <TaiTuc m={m} ctx={ctx} month={month} />
          ),
          'LOP',
        )}
      </ReportSection>
      <ReportSection tier="t1" k="lop">
        {body('lop', (m) => (
          <Lop m={m} ctx={ctx} />
        ))}
      </ReportSection>
    </>
  );
}

/** Thẻ đang tải của một phần (lỗi dùng ErrorCard chung, 14.5). */
function StateCard({ text }: { text: string }) {
  return (
    <div className="card s12 hauto">
      <div className="ch-f" style={{ marginTop: 0 }}>
        {text}
      </div>
    </div>
  );
}

/** Thẻ «Chưa có số liệu» khi chỉ số không có dòng nào. */
function Empty({ eb, span = 's6' }: { eb: string; span?: 's4' | 's6' | 's8' | 's12' }) {
  return (
    <ChartCard eb={eb} span={span} h="hauto">
      <EmptyNote />
    </ChartCard>
  );
}

/** Lối sang Cấu hình › Mục tiêu tháng (CH-10), chỉ hiện với người được vào màn đó. */
function TargetEntry() {
  const access = useAccess();
  if (checkRoute(CRM_MENU, TARGET_SLUG, access).status !== 'ok') return null;
  return (
    <Link className="fchip" to={`/crm/${TARGET_SLUG}`}>
      Nhập mục tiêu
    </Link>
  );
}

/**
 * Chưa cơ sở nào có mục tiêu (Soi UX báo cáo Lô 3, dòng 6): không vẽ thanh rỗng, vạch «Mục tiêu», «Nhịp hôm nay»;
 * chỉ so số giữa các cơ sở, kèm lối «Nhập mục tiêu».
 */
function NoTargetCard({
  span,
  eb,
  title,
  rows,
}: {
  span: 's4' | 's8';
  eb: string;
  title: string;
  rows: HBarRow[];
}) {
  return (
    <ChartCard span={span} sec="ketqua" eb={eb} title={title} ctl={<TargetEntry />}>
      <HBarsChart rows={rows} lw={52} rw={84} min={0} />
    </ChartCard>
  );
}

/** Dòng «Chậm nhịp» dưới ô KPI (14.5, PaceLagRow): mỗi cơ sở có mục tiêu một mục. */
const lagOf = (rows: { b: ReportBranch; v: number | null; s: Status | null }[]): PaceLagItem[] =>
  rows
    .filter((x) => x.v != null)
    .map((x) => ({ code: x.b.code, name: x.b.name, slot: x.b.slot, ratio: x.v ?? 0, status: x.s }));

const tipRow = (b: ReportBranch, n: string, v: string) => ({ c: csColor(b.slot), n, v });

/** Dòng tóm tắt đầu trang: % mục tiêu doanh số toàn công ty và cơ sở kéo số xuống. */
function Summary({ m, ctx, month }: { m: SectionResult['metrics']; ctx: Ctx; month: string }) {
  const ds = m.M01_DOANH_SO;
  const total = reach(num(ds?.value), num(ds?.target));
  const rows = joinBranches(ds?.by_branch, ctx.branches).map((x) => ({
    ...x,
    v: reach(num(x.r.value), num(x.r.target)),
  }));
  const worst = pick(rows, (x) => x.v);
  // Như bản mẫu: cơ sở kéo số xuống kèm tỉ lệ chốt sau test (M06 bước CHOT) và tỉ lệ tái tục (M10).
  const closeOf = (id: string) => branchRates(m, id).close;
  const renewOf = (id: string) => branchRates(m, id).renew;
  if (total == null) return null;
  return (
    <div className="summary">
      <span className="sic">
        <IcSpark />
      </span>
      <span>
        {monthShort(month)}: đạt <b>{fP(total)} mục tiêu doanh số</b>
        {ctx.pace < 1 ? ` khi nhịp là ${fP(ctx.pace)}` : ''} <Dot s={st(ds?.status) ?? 'w'} />
        {worst && worst.v != null ? (
          <>
            . <b>{worst.b.name}</b> kéo số chung xuống: đạt {fP(worst.v)} mục tiêu
            {closeOf(worst.b.id) != null
              ? `, tỉ lệ chốt sau test ${fP(closeOf(worst.b.id) ?? 0)}`
              : ''}
            {renewOf(worst.b.id) != null ? `, tái tục ${fP(renewOf(worst.b.id) ?? 0)}` : ''}.
          </>
        ) : (
          '.'
        )}
      </span>
    </div>
  );
}

/* ------------------------------ Kết quả ------------------------------ */

function KetQua({ m, ctx }: { m: SectionResult['metrics']; ctx: Ctx }) {
  const ds = m.M01_DOANH_SO;
  const hs = m.M02_HS_MOI;
  const parts = (ds?.parts ?? {}) as Record<string, unknown>;
  const dsRows = joinBranches(ds?.by_branch, ctx.branches).map(({ b, r }) => ({
    b,
    value: num(r.value),
    target: num(r.target),
    v: reach(num(r.value), num(r.target)),
    s: st(r.status),
    parts: (r.parts ?? {}) as Record<string, unknown>,
  }));
  // Mục tiêu và kỳ so sánh của DS mới, DS tái tục (mig 921, Q-70).
  const ptgt = (ds?.parts_target ?? {}) as Record<string, unknown>;
  const pcmp = (ds?.parts_cmp ?? {}) as Record<string, unknown>;
  const panels = joinBranches(ds?.by_branch, ctx.branches).map(({ b, r }) => ({
    cs: b.slot,
    name: b.name,
    sub: fMoney(num(r.value) ?? 0),
    months: ((r.months12 ?? []) as Record<string, unknown>[]).map((x, i, all) => {
      const sum = (num(x.new) ?? 0) + (num(x.renew) ?? 0) + (num(x.renew_out) ?? 0);
      // Tháng đang chạy: dự báo cả tháng theo nhịp (bản mẫu «Dự báo phần còn lại»), chỉ để vẽ, không lưu.
      const fc = i === all.length - 1 && ctx.pace > 0 && ctx.pace < 1 ? sum / ctx.pace : null;
      return {
        label: monthShort(String(x.month).slice(0, 7)),
        moi: toTrieu(num(x.new) ?? 0),
        tt: toTrieu((num(x.renew) ?? 0) + (num(x.renew_out) ?? 0)),
        target: num(x.target) == null ? null : toTrieu(num(x.target) ?? 0),
        forecast: fc == null ? null : toTrieu(fc),
      };
    }),
  }));
  const hsRows = joinBranches(hs?.by_branch, ctx.branches).map(({ b, r }) => ({
    b,
    value: num(r.value),
    target: num(r.target),
    v: reach(num(r.value), num(r.target)),
    s: st(r.status),
  }));
  const kpi = (
    label: string,
    icon: ReactNode,
    value: number,
    cmp: number | null,
    target: number | null,
    status: Status | null,
    fmt: (v: number) => string,
    extra?: Partial<Kpi>,
  ): Kpi => ({
    label,
    icon,
    value,
    target,
    pace: ctx.pace,
    status,
    fmt,
    delta: <DeltaPill cur={value} prev={cmp} />,
    deltaLabel: ctx.cmpLabel,
    ...extra,
  });
  const items: Kpi[] = [
    kpi(
      'Doanh số',
      <IcMoney />,
      num(ds?.value) ?? 0,
      num(ds?.cmp),
      num(ds?.target),
      st(ds?.status),
      fMoney,
      {
        hero: true,
        lag: lagOf(dsRows),
      },
    ),
    kpi(
      'Doanh số mới',
      <IcGrowth />,
      num(parts.new) ?? 0,
      num(pcmp.new),
      num(ptgt.new),
      null,
      fMoney,
    ),
    kpi(
      'Doanh số tái tục',
      <IcRenew />,
      (num(parts.renew) ?? 0) + (num(parts.renew_out) ?? 0),
      num(pcmp.renew),
      num(ptgt.renew),
      null,
      fMoney,
    ),
    kpi(
      'Học sinh mới',
      <IcStudent />,
      num(hs?.value) ?? 0,
      num(hs?.cmp),
      num(hs?.target),
      st(hs?.status),
      fN,
      { lag: lagOf(hsRows) },
    ),
  ];
  const worst = pick(dsRows, (x) => x.v);
  const hsW = pick(hsRows, (x) => x.v);
  const months = ((ds?.series as { months12?: unknown } | undefined)?.months12 ?? []) as Record<
    string,
    unknown
  >[];
  const m3 = m.M03_DS_TREN_HS_MOI;
  const m3Rows = joinBranches(m3?.by_branch, ctx.branches).map(({ b, r }) => ({
    b,
    v: num(r.value),
    cmp: num(r.cmp),
  }));
  const m3Avg = num(m3?.value);
  const m3W = pick(m3Rows, (x) => x.v);
  const m4 = m.M04_CHIET_KHAU;
  const m4Rows = joinBranches(m4?.by_branch, ctx.branches).map(({ b, r }) => ({
    b,
    v: num(r.value),
  }));
  const m4Avg = num(m4?.value);
  const gap = ctx.th.bc_discount_gap_pp;
  const m4W = pick(m4Rows, (x) => x.v, true);
  // Vế «CSx hụt mục tiêu n/6 tháng gần nhất»: cơ sở kéo số xuống (worst), tháng đang chạy so với nhịp.
  const missN = (() => {
    if (!worst) return null;
    const ms = (
      (ds?.by_branch?.find((r) => r.branch_id === worst.b.id)?.months12 ?? []) as Record<
        string,
        unknown
      >[]
    ).slice(-MISS_WINDOW);
    const rated = ms.filter((x) => num(x.target) != null);
    if (rated.length < MISS_WINDOW) return null;
    return rated.filter((x, i) => {
      const sum = (num(x.new) ?? 0) + (num(x.renew) ?? 0) + (num(x.renew_out) ?? 0);
      const k = i === rated.length - 1 ? ctx.pace : 1;
      return sum < (num(x.target) ?? 0) * k;
    }).length;
  })();
  const ttShare = (() => {
    const tot = months.reduce(
      (a, x) => a + (num(x.new) ?? 0) + (num(x.renew) ?? 0) + (num(x.renew_out) ?? 0),
      0,
    );
    const tt = months.reduce((a, x) => a + (num(x.renew) ?? 0) + (num(x.renew_out) ?? 0), 0);
    return tot ? tt / tot : null;
  })();
  return (
    <>
      <KpiStrip items={items} />
      {dsRows.length && !hasTarget(dsRows) ? (
        <NoTargetCard
          span="s8"
          eb={`Doanh số tháng · ${dsRows.length} cơ sở`}
          title="Chưa có mục tiêu doanh số tháng này"
          rows={dsRows.map((x) => ({
            cs: x.b.slot,
            name: x.b.code,
            v: x.value ?? 0,
            lab: fMoney(x.value ?? 0),
            tip: { title: x.b.name, rows: [tipRow(x.b, 'Doanh số', fMoney(x.value ?? 0))] },
          }))}
        />
      ) : dsRows.length ? (
        <ChartCard
          span="s8"
          sec="ketqua"
          bad={worst?.s === 'b'}
          eb={`Doanh số so mục tiêu · ${dsRows.length} cơ sở`}
          title={
            worst?.v != null
              ? `${worst.b.name} chậm nhịp nhất: đạt ${fP(worst.v)} mục tiêu${ctx.pace < 1 ? ` khi nhịp hôm nay là ${fP(ctx.pace)}` : ''}`
              : 'Chưa có mục tiêu doanh số tháng này'
          }
          foot={progressFoot(ctx.pace, reach(num(ds?.value), num(ds?.target)) != null)}
        >
          <ProgressChart
            rows={dsRows.map((x) => ({
              cs: x.b.slot,
              name: x.b.name,
              v: x.v ?? 0,
              st: x.s,
              val: fMoney(x.value ?? 0),
              pct: x.v == null ? '—' : fP(x.v),
              tip: {
                title: x.b.name,
                rows: [
                  tipRow(x.b, 'Doanh số', fMoney(x.value ?? 0)),
                  { n: 'Mục tiêu', v: x.target == null ? 'Chưa có' : fMoney(x.target) },
                  { n: 'Đạt', v: x.v == null ? '—' : fP(x.v) },
                ],
              },
            }))}
            pace={ctx.pace}
            {...(reach(num(ds?.value), num(ds?.target)) != null
              ? { avg: reach(num(ds?.value), num(ds?.target)) ?? 0 }
              : {})}
            rw={124} // allow-number: hình học (px) chép từ bản mẫu
          />
        </ChartCard>
      ) : (
        <Empty eb="Doanh số so mục tiêu" span="s8" />
      )}
      {hsRows.length && !hasTarget(hsRows) ? (
        <NoTargetCard
          span="s4"
          eb="Học sinh mới trong tháng"
          title="Chưa có mục tiêu HS mới"
          rows={hsRows.map((x) => ({
            cs: x.b.slot,
            name: x.b.code,
            v: x.value ?? 0,
            lab: fN(x.value ?? 0),
            tip: { title: x.b.name, rows: [tipRow(x.b, 'HS mới', fN(x.value ?? 0))] },
          }))}
        />
      ) : hsRows.length ? (
        <ChartCard
          span="s4"
          sec="ketqua"
          eb="Học sinh mới so mục tiêu"
          title={
            hsW?.v != null
              ? `${hsW.b.name} mới đạt ${fP(hsW.v)} mục tiêu HS mới`
              : 'Chưa có mục tiêu HS mới'
          }
          foot={`Mục tiêu do trưởng cơ sở nhập · ${progressFoot(ctx.pace, false)}`}
        >
          <ProgressChart
            rows={hsRows.map((x) => ({
              cs: x.b.slot,
              name: x.b.code,
              v: x.v ?? 0,
              st: x.s,
              val: `${fN(x.value ?? 0)}/${x.target == null ? '—' : fN(x.target)}`,
              pct: x.v == null ? '—' : fP(x.v),
              tip: {
                title: x.b.name,
                rows: [
                  tipRow(x.b, 'HS mới', fN(x.value ?? 0)),
                  { n: 'Mục tiêu', v: x.target == null ? 'Chưa có' : fN(x.target) },
                ],
              },
            }))}
            pace={ctx.pace}
            lw={52}
            rw={84}
          />
        </ChartCard>
      ) : (
        <Empty eb="Học sinh mới so mục tiêu" span="s4" />
      )}
      <ChartCard
        span="s12"
        h="h300"
        sec="ketqua"
        eb="Doanh số 12 tháng · Mới (đậm) và Tái tục (nhạt) · cùng thang"
        title={
          ttShare != null
            ? `Tái tục chiếm ${fP(ttShare)} doanh số 12 tháng${worst && missN ? `; ${worst.b.name} hụt mục tiêu ${missN}/${MISS_WINDOW} tháng gần nhất` : ''}`
            : 'Chưa có doanh số 12 tháng'
        }
        tools={
          <Legend
            items={[
              { label: 'Mới', color: 'var(--text-3)' },
              { label: 'Tái tục', color: 'color-mix(in srgb,var(--text-3) 45%,var(--surface))' },
              { label: 'Mục tiêu', color: 'var(--text-2)', kind: 'line' },
              ...(ctx.pace < 1
                ? [
                    {
                      label: 'Dự báo phần còn lại',
                      color:
                        'repeating-linear-gradient(45deg,var(--text-3) 0 1.5px,transparent 1.5px 4px)', // allow-number: vân chéo chép bản mẫu
                    },
                  ]
                : []),
            ]}
          />
        }
        foot={
          <>
            Đơn nạp từ dữ liệu cũ trước 07/2026 chưa có giá{' '}
            <DataChip why="Đơn nạp từ dữ liệu cũ không có giá, nên doanh số các tháng đó bị thiếu" />
          </>
        }
      >
        <SmallMultiples12 panels={panels} />
      </ChartCard>
      {m3Rows.length ? (
        <ChartCard
          span="s6"
          sec="ketqua"
          eb="Doanh số trên mỗi HS mới"
          title={
            m3W?.v != null
              ? `${m3W.b.name} thu ${fMoney(m3W.v)} mỗi HS mới, thấp nhất hệ thống`
              : 'Chưa có HS mới'
          }
          foot="Giảm thì đang bán gói ngắn hoặc giảm giá sâu"
        >
          <HBarsChart
            rows={m3Rows.map((x) => ({
              cs: x.b.slot,
              name: x.b.name,
              v: toTrieu(x.v ?? 0),
              lab: x.v == null ? '—' : fMoney(x.v),
              tip: {
                title: x.b.name,
                rows: [
                  tipRow(x.b, 'DS / HS mới', x.v == null ? '—' : fMoney(x.v)),
                  { n: 'Kỳ so sánh', v: x.cmp == null ? '—' : fMoney(x.cmp) },
                ],
              },
            }))}
            min={0}
            refs={
              m3Avg != null
                ? [
                    {
                      v: toTrieu(m3Avg),
                      label: `TB hệ thống ${fMoney(m3Avg)}`,
                      cls: 'avg',
                      bottom: true,
                    },
                  ]
                : []
            }
          />
        </ChartCard>
      ) : (
        <Empty eb="Doanh số trên mỗi HS mới" />
      )}
      {m4Rows.length ? (
        <ChartCard
          span="s6"
          sec="ketqua"
          bad={gap != null && m4W?.v != null && m4Avg != null && m4W.v > m4Avg + gap}
          eb="% chiết khấu trên doanh số mới"
          title={
            m4W?.v != null && m4Avg != null
              ? m4W.v > m4Avg
                ? `${m4W.b.name} chiết khấu ${fD(m4W.v, 1)}%, cao hơn trung bình ${fD(m4W.v - m4Avg, 1)} điểm`
                : `Không cơ sở nào chiết khấu cao hơn trung bình ${fD(m4Avg, 1)}%`
              : /* Soi UX BC vòng hai (dòng 4): có DS mới mà không tính được % thì nói lý do, không ghi «Chưa có đơn mới». */
                (num(parts.new) ?? 0) > 0
                ? 'Chưa tính được: đơn mới trong kỳ chưa có giá niêm yết'
                : 'Chưa có đơn mới'
          }
          {...(gap != null
            ? { foot: `Cao hơn trung bình ${fD(gap, 0)} điểm: kèm lại kịch bản tư vấn` }
            : {})}
        >
          <HBarsChart
            rows={m4Rows.map((x) => ({
              cs: x.b.slot,
              name: x.b.name,
              v: x.v ?? 0,
              lab: x.v == null ? '—' : `${fD(x.v, 1)}%`,
              st:
                x.v == null || m4Avg == null || gap == null
                  ? null
                  : x.v > m4Avg + gap
                    ? 'b'
                    : x.v > m4Avg
                      ? 'w'
                      : 'g',
              tip: {
                title: x.b.name,
                rows: [
                  tipRow(x.b, 'Chiết khấu', x.v == null ? '—' : `${fD(x.v, 1)}%`),
                  { n: 'TB hệ thống', v: m4Avg == null ? '—' : `${fD(m4Avg, 1)}%` },
                ],
              },
            }))}
            min={0}
            refs={[
              ...(m4Avg != null
                ? [{ v: m4Avg, label: `TB ${fD(m4Avg, 1)}%`, cls: 'avg' as const, bottom: true }]
                : []),
              ...(m4Avg != null && gap != null
                ? [{ v: m4Avg + gap, label: `Ngưỡng TB + ${fD(gap, 0)} điểm` }]
                : []),
            ]}
          />
        </ChartCard>
      ) : (
        <Empty eb="% chiết khấu trên doanh số mới" />
      )}
    </>
  );
}

/* ------------------------------ Tuyển sinh ------------------------------ */

const STEP_NAME: Record<string, [string, string]> = {
  KHACH_MOI: ['Lead', 'Lead'],
  CO_HOI: ['Cơ hội', 'Cơ hội'],
  HEN_TEST: ['Hẹn test', 'Hẹn'],
  DA_TEST: ['Đã test', 'Test'],
  CHOT: ['Chốt', 'Chốt'],
};
const RATE_NAME: Record<string, string> = {
  CO_HOI: 'Lead → Cơ hội',
  HEN_TEST: 'Cơ hội → Hẹn test',
  DA_TEST: 'Hẹn test → Đã test',
  CHOT: 'Đã test → Chốt',
};
/** Số lý do nhiều nhất hiện riêng trong bảng cơ hội mất, như bản mẫu; còn lại gộp «Lý do khác». */
/** Mã nhóm học lực mig 917 trả khi phiếu chưa có nhóm con xếp loại (không có trong danh mục). */
const NO_LEVEL = 'CHUA_PHAN_LOAI';
/** Số tháng gần nhất xét «hụt mục tiêu n/6», như bản mẫu. */
const MISS_WINDOW = 6; // allow-number: cửa sổ câu kết luận chép từ bản mẫu
const LOSS_TOP = 4;
/** «nhiều thứ hai/ba…» trong câu kể chuyện phễu. */
const RANK: Record<number, string> = { 2: 'hai', 3: 'ba', 4: 'tư', 5: 'năm' }; // allow-number: số dòng bảng chép từ bản mẫu

function TuyenSinh({ m, ctx }: { m: SectionResult['metrics']; ctx: Ctx }) {
  const names = useCatalogNames();
  // Lô 1 (Soi UX báo cáo): ghi ngày bắt đầu lịch sử giai đoạn. Cùng khoá với thẻ Cohort mặc định (Chốt, Tuần) nên không gọi thêm máy chủ.
  const historyStart = earliestHistory(useCohort('CHOT', 'TUAN').data?.branches);
  const nameOf = (cat: string, code: string) =>
    names.data?.find((i) => i.catalog_code === cat && i.code === code)?.name ?? code;
  const fun = joinBranches(m.M05_SO_DAT_BUOC?.by_branch, ctx.branches).map(({ b, r }) => ({
    b,
    // Q-117 (mig 936): số cơ hội ONLINE ở bước đầu, tính trong cơ sở của nhân sự phụ trách (Q-98).
    online: num(r.online_count),
    steps: ((r.value ?? []) as { step: string; count: unknown }[]).map((s) => ({
      name: STEP_NAME[s.step]?.[0] ?? s.step,
      short: STEP_NAME[s.step]?.[1] ?? s.step,
      v: num(s.count) ?? 0,
    })),
  }));
  const fmax = Math.max(1, ...fun.map((x) => x.steps[0]?.v ?? 0));
  const lowClose = pick(fun, (x) => (x.steps[0]?.v ? (x.steps[4]?.v ?? 0) / x.steps[0].v : null));
  // Thứ hạng số lead của cơ sở chốt kém nhất (1 = nhiều nhất), cho câu kể chuyện như bản mẫu.
  const leadRank = lowClose
    ? fun.filter((x) => (x.steps[0]?.v ?? 0) > (lowClose.steps[0]?.v ?? 0)).length + 1
    : 0;
  const rates = joinBranches(m.M06_TI_LE_QUA_BUOC?.by_branch, ctx.branches).map(({ b, r }) => ({
    b,
    rates: (r.value ?? []) as { step: string; value: unknown; status: unknown }[],
  }));
  const sys = (m.M06_TI_LE_QUA_BUOC?.system_avg ?? {}) as Record<string, unknown>;
  let worst: { step: string; b: ReportBranch; v: number; avg: number } | null = null;
  for (const step of Object.keys(RATE_NAME)) {
    const avg = ratio(sys[step]);
    if (avg == null) continue;
    for (const x of rates) {
      const v = ratio(x.rates.find((r) => r.step === step)?.value);
      if (v != null && (!worst || avg - v > worst.avg - worst.v)) worst = { step, b: x.b, v, avg };
    }
  }
  const tested = joinBranches(m.M07_HS_DA_TEST?.by_branch, ctx.branches).map(({ b, r }) => ({
    b,
    levels: (r.levels ?? {}) as Record<string, unknown>,
  }));
  const levelCodes = Array.from(new Set(tested.flatMap((x) => Object.keys(x.levels)))).sort();
  // Hai mức học lực thấp nhất (mã xếp loại theo thứ tự danh mục, bỏ «Chưa xếp loại»): cơ sở có tỉ lệ cao nhất, như bản mẫu.
  const graded = levelCodes.filter((c) => c !== NO_LEVEL);
  const low2 = graded.length >= 3 ? graded.slice(-2) : []; // allow-number: hai mức thấp nhất, bản mẫu «Trung bình–Yếu»
  const weakLv = (() => {
    if (!low2.length) return null;
    const rows = tested
      .map((x) => {
        const all = graded.reduce((a, c) => a + (num(x.levels[c]) ?? 0), 0);
        const low = low2.reduce((a, c) => a + (num(x.levels[c]) ?? 0), 0);
        return { b: x.b, v: all ? low / all : null };
      })
      .filter((x) => x.v != null);
    if (rows.length < 2) return null;
    const w = pick(rows, (x) => x.v, true);
    return w && w.v != null
      ? { b: w.b, v: w.v, label: low2.map((c) => levelShort(nameOf('OPP_SUBSTAGE', c))).join('–') }
      : null;
  })();
  const lost = joinBranches(m.M08_CO_HOI_MAT?.by_branch, ctx.branches).map(({ b, r }) => ({
    b,
    total: num(r.value) ?? 0,
    reasons: (r.reasons ?? {}) as Record<string, unknown>,
  }));
  const reasonNames = (m.M08_CO_HOI_MAT?.reason_names ?? {}) as Record<string, string>;
  const lt = lossTable(lost, reasonNames, LOSS_TOP);
  const lostAll = lt.all;
  const topLine = lt.lines[0];
  const oddIdx = lt.topOf.findIndex((k) => k != null && topLine != null && k !== topLine.key);
  const odd = oddIdx >= 0 ? lost[oddIdx] : undefined;
  const oddReason = oddIdx >= 0 ? lt.topOf[oddIdx] : null;
  const ramp = [100, 78, 56, 36, 18]; // allow-number: độ đậm màu (%) chép từ bản mẫu
  return (
    <>
      {fun.length ? (
        <ChartCard
          span="s12"
          h="h300"
          sec="tuyensinh"
          eb="Số đạt từng bước · cơ hội tạo trong kỳ · Lead → Chốt"
          title={
            lowClose && leadRank > 1 && (lowClose.steps[0]?.v ?? 0) > 0
              ? `${lowClose.b.name} có ${fN(lowClose.steps[0]?.v ?? 0)} lead, nhiều thứ ${RANK[leadRank] ?? leadRank} hệ thống, nhưng chỉ chốt được ${fN(lowClose.steps[4]?.v ?? 0)} cơ hội`
              : lowClose && leadRank === 1 && (lowClose.steps[0]?.v ?? 0) > 0
                ? `${lowClose.b.name} có ${fN(lowClose.steps[0]?.v ?? 0)} lead, nhiều nhất hệ thống, nhưng chỉ chốt được ${fN(lowClose.steps[4]?.v ?? 0)} cơ hội`
                : lowClose
                  ? `${lowClose.b.name} chốt ${fP((lowClose.steps[4]?.v ?? 0) / (lowClose.steps[0]?.v || 1), 1)} số lead, thấp nhất hệ thống`
                  : 'Chưa có cơ hội trong kỳ'
          }
          foot={
            <>
              {historyStart
                ? `Lịch sử giai đoạn cơ hội có từ ${formatDate(historyStart)}`
                : 'Lịch sử giai đoạn cơ hội chỉ có từ khi dùng hệ thống mới'}{' '}
              <DataChip why="Phễu và cohort của những tháng trước khi có lịch sử giai đoạn chưa đáng tin" />
            </>
          }
        >
          <div className="plot">
            <div className="panes">
              {fun.map((x, i) => (
                <div
                  key={x.b.id}
                  className={i ? 'vsep' : ''}
                  style={i ? { paddingLeft: 28 } : undefined}
                  data-cs={x.b.slot}
                >
                  <div className="pt">
                    <b
                      style={{
                        color: 'var(--text)',
                        fontWeight: 600, // allow-number: độ đậm chữ chép từ bản mẫu
                      }}
                    >
                      {x.b.name}
                    </b>{' '}
                    · chốt {fP((x.steps[4]?.v ?? 0) / (x.steps[0]?.v || 1), 1)} số lead
                    {x.online ? ` · trong đó ONLINE: ${fN(x.online)}` : ''}
                  </div>
                  <FunnelChart className="pp" cs={x.b.slot} compact max={fmax} steps={x.steps} />
                </div>
              ))}
            </div>
          </div>
        </ChartCard>
      ) : (
        <Empty eb="Số đạt từng bước" span="s12" />
      )}
      <ChartCard
        span="s6"
        sec="tuyensinh"
        bad={worst != null && worst.avg - worst.v >= 0.1}
        eb="Tỉ lệ qua từng bước · so với trung bình hệ thống"
        title={
          worst
            ? `Bước ${RATE_NAME[worst.step]} đang nghẽn ở ${worst.b.name} (${fP(worst.v)} so TB ${fP(worst.avg)})`
            : 'Chưa đủ số để so từng bước'
        }
        foot={
          ctx.th.bc_avg_bad_pp != null && ctx.th.bc_avg_warn_pp != null
            ? `Ô đỏ: thấp hơn TB trên ${fN(ctx.th.bc_avg_bad_pp)} điểm · ô vàng: thấp hơn ${fN(ctx.th.bc_avg_warn_pp)}–${fN(ctx.th.bc_avg_bad_pp)} điểm`
            : 'Ô đỏ, ô vàng: thấp hơn trung bình hệ thống'
        }
      >
        <table className="steptbl">
          <thead>
            <tr>
              <th>Bước</th>
              {rates.map((x) => (
                <th key={x.b.id} data-cs={x.b.slot}>
                  <i className="sw" style={{ background: csColor(x.b.slot) }} />
                  {x.b.code}
                </th>
              ))}
              <th className="avg">TB hệ thống</th>
            </tr>
          </thead>
          <tbody>
            {Object.entries(RATE_NAME).map(([step, label]) => (
              <tr key={step}>
                <td className="st">{label}</td>
                {rates.map((x) => {
                  const r = x.rates.find((y) => y.step === step);
                  const v = ratio(r?.value);
                  const s = st(r?.status);
                  return (
                    <td key={x.b.id} className={`hc ${s === 'b' ? 'b' : s === 'w' ? 'w' : ''}`}>
                      {v == null ? '—' : fP(v)}
                    </td>
                  );
                })}
                <td className="avg">
                  {ratio(sys[step]) == null ? '—' : fP(ratio(sys[step]) ?? 0)}
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      </ChartCard>
      <CohortCard ctx={ctx} />
      {tested.length && levelCodes.length ? (
        <ChartCard
          span="s6"
          sec="tuyensinh"
          eb="Phiếu test hoàn thành theo học lực · cơ cấu 100%"
          title={
            weakLv
              ? `${weakLv.b.name} nhận nhiều học sinh yếu hơn: ${fP(weakLv.v)} ở mức ${weakLv.label}`
              : `${fN(tested.reduce((a, x) => a + Object.values(x.levels).reduce<number>((s, v) => s + (num(v) ?? 0), 0), 0))} học sinh hoàn thành phiếu test trong kỳ`
          }
          foot="Học lực xếp theo kết quả phiếu test"
        >
          <Stack100Chart
            rows={tested.map((x) => ({
              cs: x.b.slot,
              name: x.b.name,
              parts: levelCodes.map((c) => num(x.levels[c]) ?? 0),
              abs: levelCodes.map((c) => num(x.levels[c]) ?? 0),
            }))}
            defs={levelCodes.map((c, i) => ({
              name: c === NO_LEVEL ? 'Chưa xếp loại' : levelShort(nameOf('OPP_SUBSTAGE', c)),
              color: () => mix('var(--brand)', ramp[i % ramp.length] ?? 100), // allow-number: độ đậm màu (%) chép từ bản mẫu
              tc: i < 2 ? 'var(--on-strong)' : 'var(--text)',
            }))}
          />
        </ChartCard>
      ) : (
        <Empty eb="Phiếu test hoàn thành theo học lực" />
      )}
      {lostAll ? (
        <ChartCard
          span="s6"
          sec="tuyensinh"
          eb="Cơ hội đã mất theo lý do · % số cơ hội mất của từng cơ sở"
          title={
            topLine && topLine.key
              ? `Mất nhiều nhất vì «${topLine.label.toLowerCase()}» (${fP(topLine.sys)})${odd && oddReason ? `; riêng ${odd.b.code} vì «${(reasonNames[oddReason] ?? '').toLowerCase()}»` : ''}`
              : `${fN(lostAll)} cơ hội đã mất trong kỳ`
          }
        >
          <table className="steptbl losttbl">
            <thead>
              <tr>
                <th>Lý do mất</th>
                {lost.map((x) => (
                  <th key={x.b.id} data-cs={x.b.slot}>
                    <i className="sw" style={{ background: csColor(x.b.slot) }} />
                    {x.b.code}
                  </th>
                ))}
                <th className="avg">Hệ thống</th>
              </tr>
            </thead>
            <tbody>
              {lt.lines.map((l) => (
                <tr key={l.key || 'khac'}>
                  <td className="st">{l.label}</td>
                  {l.by.map((v, k) => (
                    <td
                      key={lost[k]?.b.id ?? k}
                      className="lc"
                      style={{
                        background: `color-mix(in srgb,var(--brand) ${Math.round(6 + v * 150)}%,transparent)`, // allow-number: độ đậm màu chép từ bản mẫu
                        color: v > 0.28 ? 'var(--on-strong)' : 'var(--text)', // allow-number: ngưỡng đổi màu chữ chép từ bản mẫu
                      }}
                    >
                      {fP(v)}
                    </td>
                  ))}
                  <td className="avg">{fP(l.sys)}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </ChartCard>
      ) : (
        <Empty eb="Cơ hội đã mất theo lý do" />
      )}
    </>
  );
}

const GRAINS: readonly (readonly [CohortGrain, string])[] = [
  ['NGAY', 'Ngày'],
  ['TUAN', 'Tuần'],
  ['THANG', 'Tháng'],
];
const TARGETS: readonly (readonly [CohortTarget, string])[] = [
  ['CHOT', 'Chốt'],
  ['DA_TEST', 'Đã test'],
  ['HEN_TEST', 'Hẹn test'],
];
const GRAIN_UNIT: Record<CohortGrain, [string, string]> = {
  NGAY: ['ngày', 'N'],
  TUAN: ['tuần', 'T'],
  THANG: ['tháng', 'Th'],
};

function CohortCard({ ctx }: { ctx: Ctx }) {
  const [grain, setGrain] = useState<CohortGrain>('TUAN');
  const [target, setTarget] = useState<CohortTarget>('CHOT');
  const q = useCohort(target, grain);
  const tgL = TARGETS.find((t) => t[0] === target)?.[1].toLowerCase() ?? '';
  const [uL, pf] = GRAIN_UNIT[grain];
  const cols = q.data?.meta.cols ?? 0;
  const series = (q.data?.branches ?? []).flatMap((r) => {
    const b = ctx.branches.find((x) => x.id === r.id);
    return b
      ? [
          {
            cs: b.slot,
            name: b.name,
            short: b.code,
            values: (r.average ?? []).map((v) => ratio(v)),
          },
        ]
      : [];
  });
  const k = Math.min(4, cols - 1); // allow-number: kỳ đọc câu kết luận, như bản mẫu
  const at = (s: (typeof series)[number]) => s.values[k] ?? null;
  const lo = pick(series, at);
  const hi = pick(series, at, true);
  return (
    <ChartCard
      span="s6"
      sec="tuyensinh"
      eb={`Cohort chuyển đổi · % ${tgL} luỹ kế`}
      title={
        lo && hi && k >= 0
          ? lo.name === hi.name
            ? `${lo.name}: sau ${k} ${uL} ${tgL} ${fP(at(lo) ?? 0)}`
            : `${lo.name} ${tgL} chậm nhất: sau ${k} ${uL} đạt ${fP(at(lo) ?? 0)}, ${hi.name} đạt ${fP(at(hi) ?? 0)}`
          : q.isPending
            ? 'Đang tải…'
            : 'Chưa đủ nhóm cơ hội để so'
      }
      ctl={
        <>
          <Seg label="Kỳ" options={GRAINS} value={grain} onChange={setGrain} />
          <Seg label="Bước" options={TARGETS} value={target} onChange={setTarget} />
        </>
      }
      foot={`Nhóm = cơ hội tạo cùng ${uL} · đường là trung bình có trọng số theo cỡ nhóm`}
    >
      {q.isError ? (
        <div className="ch-f">{errorOf(q.error).message}</div>
      ) : !q.isPending && !series.some((x) => x.values.some((v) => v != null)) ? (
        // Soi UX báo cáo Lô 3 (dòng 7): không đủ số thì một câu và lý do, không vẽ trục T0–T8 với đường 0%.
        <div className="ch-f">Chưa có nhóm cơ hội nào có số liệu ở kỳ và bước đang chọn.</div>
      ) : (
        cols > 0 && (
          <LinesChart
            labels={Array.from({ length: cols }, (_, i) => `${pf}${i}`)}
            series={series}
            yMin={0}
            yFmt={(v) => fP(v)}
            vFmt={(v) => fP(v)}
            xEvery={grain === 'NGAY' ? 5 : 1} // allow-number: thưa nhãn trục theo ngày, chép từ bản mẫu
            rw={96}
            tipTitle={(i) => `${pf}${i} · sau ${i} ${uL}`}
          />
        )
      )}
    </ChartCard>
  );
}

/* ------------------------------ Tái tục & quy mô ------------------------------ */

function monthSeries(mt: Record<string, unknown> | undefined) {
  return ((mt?.series ?? []) as { month?: string; week?: string; value: unknown }[]).map((x) => ({
    label: x.month
      ? monthShort(x.month.slice(0, 7))
      : `${String(x.week).slice(8, 10)}/${String(x.week).slice(5, 7)}`,
    v: x.value,
  }));
}

/** Đường theo từng cơ sở (mig 921: by_branch[].series), giá trị đổi bằng `conv`. */
function branchLines(
  mt: Metric | undefined,
  branches: ReportBranch[],
  conv: (v: unknown) => number | null,
) {
  return joinBranches(mt?.by_branch, branches).map(({ b, r }) => ({
    cs: b.slot,
    name: b.name,
    short: b.code,
    values: monthSeries(r).map((x) => conv(x.v)),
  }));
}

function TaiTuc({ m, ctx, month }: { m: SectionResult['metrics']; ctx: Ctx; month: string }) {
  const due = joinBranches(m.M09_PHIEU_DEN_LUOT?.by_branch, ctx.branches).map(({ b, r }) => {
    const t = (r.this_month ?? {}) as Record<string, unknown>;
    return {
      b,
      chot: num(t.chot) ?? 0,
      open: (num(t.open_cnt) ?? 0) + (num(t.no_ticket) ?? 0),
      lost: num(t.lost) ?? 0,
      stop: num(t.stopped) ?? 0,
    };
  });
  const lostW = pick(due, (x) => x.lost, true);
  const m10 = m.M10_TAI_TUC;
  const tt = joinBranches(m10?.by_branch, ctx.branches).map(({ b, r }) => ({
    b,
    v: ratio(r.value),
    n: num(r.n),
    s: st(r.status),
  }));
  const ttW = pick(tt, (x) => x.v);
  const renewBad = ctx.th.bc_renew_bad_pct;
  const ttSeries = monthSeries(m10);
  const ttLines = branchLines(m10, ctx.branches, ratio);
  const ttEmpty =
    tt.every((x) => x.v == null) && ttLines.every((l) => l.values.every((v) => v == null));
  const m11 = m.M11_DS_MOI_PHIEU;
  const dsp = joinBranches(m11?.by_branch, ctx.branches).map(({ b, r }) => ({
    b,
    v: num(r.value),
  }));
  const dspAvg = num(m11?.value);
  const dspW = pick(dsp, (x) => x.v);
  const next = joinBranches(m.M12_TIEM_NANG?.by_branch, ctx.branches).map(({ b, r }) => ({
    b,
    value: num(r.value),
    target: num(r.target),
    v: reach(num(r.value), num(r.target)),
  }));
  const nextW = pick(next, (x) => x.v);
  // shiftMonth lùi n tháng: tháng sau là -1.
  const nextMonth = shiftMonth(month, -1);
  const m14 = m.M14_TI_LE_ROI;
  const roi = joinBranches(m14?.by_branch, ctx.branches).map(({ b, r }) => ({
    b,
    v: ratio(r.dropout),
    s: st(r.status),
  }));
  const roiW = pick(roi, (x) => x.v, true);
  const dropBad = ctx.th.bc_dropout_bad_pct;
  const m13 = m.M13_DANG_HOC;
  const act = joinBranches(m13?.by_branch, ctx.branches).map(({ b, r }) => ({
    b,
    end: num(r.value) ?? 0,
    start: num(r.start) ?? 0,
    inn: num(r.in) ?? 0,
    out: num(r.out) ?? 0,
  }));
  const net = (x: (typeof act)[number]) => x.end - x.start;
  const netW = pick(act, net);
  const actSeries = monthSeries(m13);
  const m15 = m.M15_CHUYEN_CAN;
  const cc = joinBranches(m15?.by_branch, ctx.branches).map(({ b, r }) => ({
    b,
    v: ratio(r.value),
    s: st(r.status),
  }));
  const ccW = pick(cc, (x) => x.v);
  const ccSeries = monthSeries(m15);
  const ccLines = branchLines(m15, ctx.branches, ratio);
  const bad = ctx.th.bc_attend_bad_pct;
  return (
    <>
      {due.length ? (
        <ChartCard
          span="s4"
          sec="taituc"
          eb="Phiếu đến lượt tháng này"
          title={
            lostW && lostW.lost
              ? `${lostW.b.name} đã mất ${fN(lostW.lost)} phiếu, nhiều nhất hệ thống`
              : 'Chưa có phiếu mất'
          }
        >
          <StackColsChart
            cw={34}
            groups={due.map((x) => ({
              cs: x.b.slot,
              name: x.b.code,
              parts: [x.chot, x.open, x.lost, x.stop],
            }))}
            defs={[
              {
                name: 'Đã chốt',
                color: (c) => (c ? csColor(c) : 'var(--text-3)'),
                tc: 'var(--on-strong)',
              },
              {
                name: 'Còn mở',
                color: (c) => mix(c ? csColor(c) : 'var(--text-3)', 40),
                tc: 'var(--text)',
              },
              { name: 'Mất', color: () => 'var(--cmp)', tc: 'var(--text)' },
              { name: 'Dừng học', color: () => mix('var(--cmp)', 45), tc: 'var(--text)' },
            ]}
          />
        </ChartCard>
      ) : (
        <Empty eb="Phiếu đến lượt tháng này" span="s4" />
      )}
      <ChartCard
        span="s8"
        sec="taituc"
        bad={ttW?.s === 'b'}
        eb={`Tỉ lệ tái tục${renewBad != null ? ` · ngưỡng ${fD(renewBad, 0)}%` : ''}`}
        title={
          ttW?.v != null
            ? `${ttW.b.name} tái tục ${fP(ttW.v)}, thấp nhất hệ thống`
            : 'Chưa có phiếu chốt hay mất trong kỳ'
        }
        foot={
          <>
            Không tính phiếu học sinh dừng học (lý do hệ thống «Học sinh dừng học»)
            {!ttEmpty && tt.every((x) => x.v == null) && (
              <>
                {' '}
                <DataChip why="Chưa có phiếu tái tục chốt hay mất trong kỳ để tính tỉ lệ" />
              </>
            )}
          </>
        }
      >
        {ttEmpty ? (
          // Soi UX báo cáo Lô 3 (dòng 7): cả tháng này và 12 tháng đều «—» thì một câu, không vẽ trục 12 tháng rỗng.
          <div className="ch-f">
            Chưa có phiếu tái tục chốt hay mất trong 12 tháng để tính tỉ lệ.
          </div>
        ) : (
          <div className="plot">
            <div className="panes">
              <div style={{ flex: 0.85 }}>
                <div className="pt">
                  {monthShort(month)} · {tt.length} cơ sở
                </div>
                <HBarsChart
                  rows={tt.map((x) => ({
                    cs: x.b.slot,
                    name: x.b.code,
                    v: x.v ?? 0,
                    lab: x.v == null ? '—' : fP(x.v),
                    st: x.s,
                    tip: {
                      title: x.b.name,
                      rows: [
                        tipRow(x.b, 'Tỉ lệ tái tục', x.v == null ? '—' : fP(x.v)),
                        { n: 'Phiếu chốt + mất', v: fN(x.n ?? 0) },
                      ],
                    },
                  }))}
                  lw={52}
                  rw={44}
                  min={0}
                  max={1}
                  refs={
                    renewBad != null
                      ? [{ v: ratio(renewBad) ?? 0, label: `Ngưỡng ${fD(renewBad, 0)}%` }]
                      : []
                  } // allow-number: đơn vị phần trăm
                />
              </div>
              <div className="vsep" style={{ paddingLeft: 28, flex: 1.15 }}>
                <div className="pt">12 tháng</div>
                <LinesChart
                  labels={ttSeries.map((x) => x.label)}
                  series={ttLines}
                  yMin={0}
                  yMax={1}
                  {...(renewBad != null
                    ? { refs: [{ v: ratio(renewBad) ?? 0, label: `Ngưỡng ${fD(renewBad, 0)}%` }] }
                    : {})} // allow-number: đơn vị phần trăm
                  yFmt={(v) => fP(v)}
                  vFmt={(v) => fP(v)}
                  xEvery={2}
                  rw={76}
                  lw={36}
                />
              </div>
            </div>
          </div>
        )}
      </ChartCard>
      {dsp.length ? (
        <ChartCard
          span="s4"
          sec="taituc"
          eb="Doanh số trên mỗi phiếu chốt"
          title={
            dspW?.v != null
              ? `${dspW.b.name} bán gói tái tục nhỏ nhất: ${fMoney(dspW.v)} mỗi phiếu`
              : 'Chưa có phiếu chốt'
          }
        >
          <HBarsChart
            rows={dsp.map((x) => ({
              cs: x.b.slot,
              name: x.b.code,
              v: toTrieu(x.v ?? 0),
              lab: x.v == null ? '—' : fMoney(x.v),
              tip: {
                title: x.b.name,
                rows: [
                  tipRow(x.b, 'DS / phiếu chốt', x.v == null ? '—' : fMoney(x.v)),
                  { n: 'TB hệ thống', v: dspAvg == null ? '—' : fMoney(dspAvg) },
                ],
              },
            }))}
            lw={52}
            min={0}
            refs={
              dspAvg != null
                ? [{ v: toTrieu(dspAvg), label: `TB ${fMoney(dspAvg)}`, cls: 'avg', bottom: true }]
                : []
            }
          />
        </ChartCard>
      ) : (
        <Empty eb="Doanh số trên mỗi phiếu chốt" span="s4" />
      )}
      {next.length ? (
        <ChartCard
          span="s4"
          sec="taituc"
          bad={nextW?.v != null && nextW.v < 1}
          eb={`Tái tục tiềm năng ${monthShort(nextMonth)} so mục tiêu`}
          title={
            nextW?.v != null
              ? `${nextW.b.name} chỉ có ${fP(nextW.v)} mục tiêu tái tục tháng sau`
              : 'Chưa có mục tiêu tái tục tháng sau'
          }
          foot="Thiếu so mục tiêu thì bù bằng tuyển mới"
        >
          <ProgressChart
            rows={next.map((x) => ({
              cs: x.b.slot,
              name: x.b.code,
              v: x.v ?? 0,
              st: x.v == null ? null : x.v >= 1 ? 'g' : 'b',
              val: fMoney(x.value ?? 0),
              pct: x.v == null ? '—' : fP(x.v),
              tip: {
                title: `${x.b.name} · ${monthShort(nextMonth)}`,
                rows: [
                  tipRow(x.b, 'Tiềm năng', fMoney(x.value ?? 0)),
                  { n: 'Mục tiêu tái tục', v: x.target == null ? 'Chưa có' : fMoney(x.target) },
                ],
              },
            }))}
            lw={46}
            rw={112} // allow-number: hình học (px) chép từ bản mẫu
          />
        </ChartCard>
      ) : (
        <Empty eb={`Tái tục tiềm năng ${monthShort(nextMonth)} so mục tiêu`} span="s4" />
      )}
      {roi.length ? (
        <ChartCard
          span="s4"
          sec="taituc"
          bad={roiW?.s === 'b'}
          eb={`Tỉ lệ dừng học giữa chừng${dropBad != null ? ` · ngưỡng ${fD(dropBad, 0)}%` : ''}`}
          title={
            roiW?.v != null
              ? `${roiW.b.name} có ${fP(roiW.v, 1)} học sinh dừng giữa chừng`
              : 'Chưa có học sinh đang học đầu kỳ'
          }
          foot="Không tính học sinh hết gói không tái tục"
        >
          <HBarsChart
            rows={roi.map((x) => ({
              cs: x.b.slot,
              name: x.b.code,
              v: x.v ?? 0,
              lab: x.v == null ? '—' : fP(x.v, 1),
              st: x.s,
              tip: {
                title: x.b.name,
                rows: [tipRow(x.b, 'Dừng giữa chừng', x.v == null ? '—' : fP(x.v, 1))],
              },
            }))}
            lw={52}
            min={0}
            refs={
              dropBad != null
                ? [{ v: ratio(dropBad) ?? 0, label: `Ngưỡng ${fD(dropBad, 0)}%` }]
                : []
            } // allow-number: đơn vị phần trăm
          />
        </ChartCard>
      ) : (
        <Empty eb="Tỉ lệ dừng học giữa chừng" span="s4" />
      )}
      <ChartCard
        span="s6"
        sec="taituc"
        bad={netW != null && net(netW) < 0}
        eb="Học sinh đang học cuối kỳ · tăng giảm ròng"
        // Soi UX BC vòng hai (dòng 7): cộng các cơ sở có thể lớn hơn số đầu trang vì một em học hai cơ sở tính ở cả hai.
        foot="Em học hai cơ sở tính ở cả hai cơ sở; số đầu trang đếm mỗi em một lần"
        title={
          netW && net(netW) < 0
            ? `${netW.b.name} giảm ròng ${fN(Math.abs(net(netW)))} học sinh`
            : 'Mọi cơ sở giữ hoặc tăng số học sinh đang học'
        }
      >
        <div className="plot">
          <div className="panes">
            <div>
              <div className="pt">Cuối kỳ · ròng trong kỳ</div>
              <HBarsChart
                rows={act.map((x) => ({
                  cs: x.b.slot,
                  name: x.b.code,
                  v: x.end,
                  lab: `${fN(x.end)}  ${net(x) >= 0 ? '+' : '−'}${fN(Math.abs(net(x)))}`,
                  st: net(x) >= 0 ? 'g' : 'b',
                  tip: {
                    title: x.b.name,
                    rows: [
                      tipRow(x.b, 'Đầu kỳ', fN(x.start)),
                      { n: 'Vào lớp', v: `+${fN(x.inn)}` },
                      { n: 'Rời lớp', v: `−${fN(x.out)}` },
                      { n: 'Cuối kỳ', v: fN(x.end) },
                    ],
                    foot: `Ròng ${net(x) >= 0 ? '+' : '−'}${fN(Math.abs(net(x)))}`,
                    fc: net(x) >= 0 ? 'g' : 'b',
                  },
                }))}
                lw={52}
                rw={72}
                min={0}
              />
            </div>
            <div className="vsep" style={{ paddingLeft: 28 }}>
              <div className="pt">12 tháng</div>
              <LinesChart
                labels={actSeries.map((x) => x.label)}
                series={branchLines(m13, ctx.branches, num)}
                yMin={0}
                yFmt={fN}
                vFmt={fN}
                xEvery={3}
                rw={70}
                lw={36}
              />
            </div>
          </div>
        </div>
      </ChartCard>
      <ChartCard
        span="s6"
        sec="taituc"
        bad={ccW?.s === 'b'}
        eb={`Chuyên cần · theo tuần${bad != null ? ` · ngưỡng cảnh báo ${fD(bad, 0)}%` : ''}`}
        title={
          ccW?.v != null
            ? `${ccW.b.name} chuyên cần cả kỳ thấp nhất, còn ${fP(ccW.v, 1)}`
            : 'Chưa có buổi điểm danh trong kỳ'
        }
        foot="Số ở tiêu đề tính cả kỳ · điểm cuối đường là tuần cuối · chuyên cần giảm thì 1–2 tháng sau tái tục giảm"
      >
        {!ccLines.some((x) => x.values.some((v) => v != null)) ? (
          // Soi UX báo cáo dòng 7 (Chat 20:49 23/12): chưa có buổi điểm danh thì một câu, không vẽ trục rỗng. Trục rỗng chỉ có
          // vạch ngưỡng nên thang co về một điểm rồi nới thành 85–185%.
          <div className="ch-f">
            Chưa có dữ liệu chuyên cần trong kỳ: chưa có buổi điểm danh nào.
          </div>
        ) : (
          <div className="plot">
            <div className="panes">
              <div style={{ flex: 1 }}>
                <LinesChart
                  labels={ccSeries.map((x) => x.label)}
                  series={ccLines}
                  // Chuyên cần không quá 100%: trục dừng ở 100%.
                  yMax={1}
                  // Soi UX báo cáo Lô 3 (dòng 10): «Dải an toàn 85–90%» làm tưởng trên 90% là không an toàn; chỉ vạch
                  // ngưỡng cảnh báo (dưới ngưỡng là xấu).
                  {...(bad != null
                    ? { refs: [{ v: ratio(bad) ?? 0, label: `Ngưỡng cảnh báo ${fD(bad, 0)}%` }] }
                    : {})} // allow-number: đơn vị phần trăm
                  yFmt={(v) => fP(v)}
                  vFmt={(v) => fP(v, 1)}
                  xEvery={2}
                  rw={76}
                  lw={36}
                />
              </div>
            </div>
          </div>
        )}
      </ChartCard>
    </>
  );
}

/* ------------------------------ Lớp ------------------------------ */

type DimKey = 'branch' | 'grade' | 'subject' | 'ctype' | 'level' | 'mode';
const DIMS: readonly (readonly [DimKey, string])[] = [
  ['branch', 'Cơ sở'],
  ['grade', 'Khối'],
  ['subject', 'Môn'],
  ['ctype', 'Loại lớp'],
  ['level', 'Trình độ'],
  ['mode', 'Hình thức'],
];
type ScaleRow = {
  key: string;
  label: string;
  classes: unknown;
  students: unknown;
  avg_size: unknown;
  fill_pct: unknown;
};

function Lop({ m, ctx }: { m: SectionResult['metrics']; ctx: Ctx }) {
  const [dim, setDim] = useState<DimKey>('branch');
  const sc = m.QUY_MO_LOP;
  const byDim = (sc?.by_dim ?? {}) as Partial<Record<DimKey, ScaleRow[]>>;
  // Chiều Cơ sở: nhãn là mã cơ sở (anh chốt 00:49 22/12), chỉ cơ sở có trên báo cáo (bỏ Hội sở nếu DB trả về).
  const rows = (byDim[dim] ?? []).flatMap((r) => {
    if (dim !== 'branch') return [r];
    const b = ctx.branches.find((x) => x.id === r.key);
    return b ? [{ ...r, label: branchLabel(b) }] : [];
  });
  const mx = Math.max(1, ...rows.map((r) => num(r.students) ?? 0));
  const big = pick(rows, (r) => num(r.students), true);
  const lowF = pick(rows, (r) => ratio(r.fill_pct));
  const avg = num(sc?.avg_size);
  const fill = ratio(sc?.fill_pct);
  const fz = joinBranches(m.M16_LAP_DAY?.by_branch, ctx.branches).map(({ b, r }) => ({
    b,
    parts: [num(r.VANG) ?? 0, num(r.VUA) ?? 0, num(r.DAY) ?? 0],
  }));
  const fzW = pick(
    fz,
    (x) => {
      const t = x.parts[0]! + x.parts[1]! + x.parts[2]!;
      return t ? x.parts[0]! / t : null;
    },
    true,
  );
  // M17 (mig 921): lớp chạm ít nhất một ngưỡng xấu, cùng luật bảng lớp Tầng 2.
  const weak = joinBranches(m.M17_LOP_CAN_CHU_Y?.by_branch, ctx.branches).map(({ b, r }) => ({
    b,
    value: num(r.value),
    total: num(r.total) ?? 0,
    fill: num(r.fill_bad) ?? 0,
    attend: num(r.attend_bad) ?? 0,
    renew: num(r.renew_bad) ?? 0,
    // Mig 970 (Soi UX báo cáo Lô 2 dòng 3): tách lớp chung và kèm riêng, cùng mẫu số với «Quy mô lớp». DB cũ chưa có thì coi như toàn lớp chung.
    groupBad: num(r.group_bad) ?? num(r.value) ?? 0,
    groupTotal: num(r.group_total) ?? num(r.total) ?? 0,
    privateBad: num(r.private_bad) ?? 0,
    privateTotal: num(r.private_total) ?? 0,
  }));
  const weakText = weakClassText;
  // Ngưỡng lấp đầy (bc_fill_low_pct, bc_fill_high_pct) cho chữ chú thích như bản mẫu.
  const lo = ctx.th.bc_fill_low_pct;
  const hi = ctx.th.bc_fill_high_pct;
  const weakW = pick(weak, (x) => (x.total ? (x.value ?? 0) / x.total : null), true);
  const dec = (v: number) => fD(v, 1);
  return (
    <>
      <ChartCard
        span="s12"
        h="hauto"
        sec="lop"
        eb="Quy mô lớp · xem theo chiều"
        title={
          big
            ? `${big.label} đông học sinh nhất (${fN(num(big.students) ?? 0)} lượt)${lowF && ratio(lowF.fill_pct) != null ? `; ${lowF.label} lấp đầy thấp nhất (${fP(ratio(lowF.fill_pct) ?? 0)})` : ''}`
            : 'Chưa có lớp đang chạy'
        }
        tools={<Seg label="Chiều" options={DIMS} value={dim} onChange={setDim} />}
        foot="Sĩ số TB và % lấp đầy chỉ tính lớp chung; kèm riêng hiện «—»"
      >
        <div className="sck">
          <div>
            {/* Q-118 (mig 936): số lớn chỉ đếm lớp chung. Chat 15:06 22/12: vẫn hiện số lớp kèm riêng (bỏ khỏi tổng, không bỏ khỏi màn). */}
            <span>Lớp đang chạy</span>
            <b>{fN(num(sc?.value) ?? 0)}</b>
            <small>
              {fN(num(sc?.group_classes) ?? 0)} lớp chung · {fN(num(sc?.private_classes) ?? 0)} kèm
              riêng
            </small>
            <small>Kèm riêng: {fN(num(sc?.private_students) ?? 0)} học sinh đang học kèm</small>
          </div>
          <div>
            <span>Học sinh trong lớp</span>
            <b>{fN(num(sc?.students) ?? 0)}</b>
            <small>một em học 2 lớp tính 2 lượt</small>
          </div>
          <div>
            <span>Sĩ số TB lớp chung</span>
            <b>{avg == null ? '—' : dec(avg)}</b>
            <small>học sinh / lớp</small>
          </div>
          <div>
            <span>% lấp đầy lớp chung</span>
            <b>{fill == null ? '—' : fP(fill)}</b>
            <small>sĩ số ÷ sĩ số tối đa</small>
          </div>
        </div>
        <div className="sc-wrap">
          <table className="sctbl">
            <thead>
              <tr>
                <th>{DIMS.find((d) => d[0] === dim)?.[1]}</th>
                <th className="num">Số lớp</th>
                <th>Số học sinh</th>
                <th className="num">Sĩ số TB</th>
                <th className="num">% lấp đầy</th>
              </tr>
            </thead>
            <tbody>
              {rows.map((r) => {
                const f = ratio(r.fill_pct);
                const a = num(r.avg_size);
                const s = num(r.students) ?? 0;
                return (
                  <tr key={r.key || r.label}>
                    <td>{r.label}</td>
                    {/* Q-118: Số lớp chỉ đếm lớp chung; hàng chỉ có kèm riêng hiện 0 (có số liệu, không phải «—», UX-I05). */}
                    <td className="num">{fN(num(r.classes) ?? 0)}</td>
                    <td>
                      <div className="scb">
                        <i style={{ width: fP(Math.max(0.02, s / mx)) }} />
                        <span>{fN(s)}</span>
                      </div>
                    </td>
                    <td className="num">{a == null ? '—' : dec(a)}</td>
                    <td
                      className={`num${f == null ? ' mut' : f < 0.5 ? ' bt' : f > 0.9 ? ' gt' : ''}`}
                    >
                      {f == null ? '—' : fP(f)}
                    </td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        </div>
      </ChartCard>
      {fz.length ? (
        <ChartCard
          span="s6"
          sec="lop"
          eb="% lấp đầy lớp chung · số lớp theo mức"
          title={
            fzW
              ? `${fzW.b.name} có ${fN(fzW.parts[0] ?? 0)} lớp ${lo != null ? `dưới ${fN(lo)}% sĩ số` : 'sĩ số vắng'}, nên xem gộp lớp`
              : 'Chưa có lớp chung đặt sĩ số tối đa'
          }
        >
          <Stack100Chart
            rows={fz.map((x) => ({ cs: x.b.slot, name: x.b.name, parts: x.parts, abs: x.parts }))}
            defs={[
              {
                name: lo != null ? `Dưới ${fN(lo)}%` : 'Vắng',
                color: () => 'var(--warn)',
                tc: '#0F172A',
              },
              {
                name: lo != null && hi != null ? `${fN(lo)}–${fN(hi)}%` : 'Vừa',
                color: () => mix('var(--brand)', 55),
                tc: 'var(--text)',
              },
              {
                name: hi != null ? `Trên ${fN(hi)}%` : 'Đầy',
                color: () => 'var(--brand)',
                tc: 'var(--on-strong)',
              },
            ]}
          />
        </ChartCard>
      ) : (
        <Empty eb="% lấp đầy lớp chung" />
      )}
      {weak.length ? (
        <ChartCard
          span="s6"
          sec="lop"
          // Chat chốt 10:46 22/12: chỉ số đếm lớp đang chạy HÔM NAY (mig 923), không theo kỳ đã chọn; nhãn ghi rõ như Bảng lớp.
          eb="Số lớp cần chú ý · lớp đang chạy hôm nay"
          title={
            weakW && (weakW.value ?? 0) > 0
              ? `${weakW.b.name} có ${weakText(weakW)} chạm ít nhất một ngưỡng xấu`
              : 'Không lớp nào chạm ngưỡng xấu'
          }
          foot={
            lo != null && ctx.th.bc_attend_bad_pct != null && ctx.th.bc_renew_bad_pct != null
              ? `Lớp xấu: chuyên cần dưới ${fN(ctx.th.bc_attend_bad_pct)}%, hoặc lấp đầy dưới ${fN(lo)}%, hoặc tái tục dưới ${fN(ctx.th.bc_renew_bad_pct)}%`
              : 'Lớp xấu: chuyên cần, lấp đầy hoặc tái tục dưới ngưỡng'
          }
        >
          <HBarsChart
            rows={weak.map((x) => ({
              cs: x.b.slot,
              name: x.b.name,
              v: x.value ?? 0,
              lab: `${fN(x.value ?? 0)} lớp`,
              tip: {
                title: x.b.name,
                rows: [
                  tipRow(x.b, 'Lớp cần chú ý', weakText(x)),
                  { n: 'Lấp đầy mức vắng', v: fN(x.fill) },
                  { n: 'Chuyên cần dưới ngưỡng', v: fN(x.attend) },
                  { n: 'Tái tục dưới ngưỡng', v: fN(x.renew) },
                ],
              },
            }))}
            rw={64}
            min={0}
          />
        </ChartCard>
      ) : (
        <Empty eb="Số lớp cần chú ý · lớp đang chạy hôm nay" />
      )}
    </>
  );
}
