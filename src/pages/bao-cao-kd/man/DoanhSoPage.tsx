// Màn «Doanh số, HS mới» của Khối Kinh doanh (BC-7, BC-8; anh duyệt bản mẫu 24/12, Q-175). Số từ app.report_sales_breakdown (mig 1076).
import { useEffect, useState } from 'react';
import { HBarsChart } from '../charts/bars';
import { fN, fP, fTr, fTrAx, toTrieu } from '../charts/format';
import { LinesChart } from '../charts/lines';
import { ChartCard, Seg } from '../charts/parts';
import { rowHeight } from '../charts/rowHeight';
import { ErrorCard, LoadingCard } from '../ReportState';
import { useReport } from '../reportContext';
import { KD_SCREENS, monthLabel } from '../reportNav';
import { monthShort } from '../t2/t2Logic';
import { useSalesBreakdown, type SalesBreakdown } from './doanh-so/salesData';
import {
  HS_DIMS,
  REV_DIMS,
  hsRows,
  hsTitle,
  revRows,
  revTitle,
  sourceSeries,
  sourceTable,
  sourceTitle,
  trendTitle,
  type HsDim,
  type RevDim,
} from './doanh-so/salesLogic';

const LABEL = KD_SCREENS.find((s) => s.key === 'doanh-so')?.label ?? '';
/** Số đường tối đa của biểu đồ theo nguồn (đủ đọc, như bản mẫu). */
const MAX_LINES = 5; // allow-number: số đường của biểu đồ
/** Màu các đường theo thứ tự, như bản mẫu. */
const LINE_COLORS = ['var(--cs4)', 'var(--cs1)', 'var(--cs2)', 'var(--cs3)', 'var(--cmp)'];

export function DoanhSoPage() {
  const { tier, month, branch, setBusy } = useReport();
  const q = useSalesBreakdown();
  useEffect(() => setBusy(q.isFetching), [q.isFetching, setBusy]);
  return (
    <>
      <div className="ph">
        <div>
          <h1>{LABEL}</h1>
          <div className="meta">
            {/* Như ba màn kia: Tổng quan công ty ghi «Toàn công ty» (Chat 14:42). */}
            {[tier === 't1' ? 'Toàn công ty' : branch?.name, monthLabel(month)]
              .filter(Boolean)
              .join(' · ')}
          </div>
        </div>
      </div>
      <div className="gd">
        {q.isError ? (
          <ErrorCard onRetry={() => void q.refetch()} />
        ) : q.data ? (
          <SalesCards d={q.data} />
        ) : tier === 't2' && branch == null ? null : (
          <LoadingCard />
        )}
      </div>
    </>
  );
}

function SalesCards({ d }: { d: SalesBreakdown }) {
  const [dim, setDim] = useState<RevDim>('nguon');
  const [hd, setHd] = useState<HsDim>('nguon');
  const dimLabel = REV_DIMS.find((x) => x[0] === dim)?.[1].toLowerCase() ?? '';
  const hdLabel = HS_DIMS.find((x) => x[0] === hd)?.[1].toLowerCase() ?? '';
  const rev = revRows(d, dim);
  const hs = hsRows(d, hd);
  const labels = d.source_months.map((m) => monthShort(m.month));
  const series = sourceSeries(d, MAX_LINES);
  const table = sourceTable(d);
  const revAll = rev.reduce((s, r) => s + r.a + r.b, 0);
  // Thẻ trống: tiêu đề đã nói «Chưa có …», không thêm câu trống thứ hai; cả hàng trống thì thấp lại (Chat 15:48).
  const h1 = rowHeight(rev.length === 0 && hs.length === 0);
  const h2 = rowHeight(series.length === 0 && table.length === 0, 'h360');
  return (
    <>
      <ChartCard
        span="s6"
        h={h1}
        eb={`Doanh số theo ${dimLabel}`}
        title={revTitle(d, dim)}
        ctl={<Seg label="Doanh số theo" options={REV_DIMS} value={dim} onChange={setDim} />}
        foot={dim === 'nguon' ? 'Theo nguồn chỉ tính đơn tuyển mới' : undefined}
      >
        {rev.length === 0 ? null : (
          <HBarsChart
            noCs
            lw={118} // allow-number: bề rộng cột tên (px), bản mẫu
            rw={74} // allow-number: bề rộng chữ cuối thanh (px), bản mẫu
            rows={rev.map((r) => ({
              name: r.name,
              v: toTrieu(r.a + r.b),
              lab: fTr(toTrieu(r.a + r.b)),
              color: r.unset ? 'var(--cmp)' : 'var(--acc)',
              tip: {
                title: r.name,
                rows:
                  dim === 'nguon' || dim === 'loai'
                    ? [
                        { c: 'var(--acc)', n: 'Doanh số', v: fTr(toTrieu(r.a)) },
                        { n: 'Tỉ trọng', v: fP(revAll ? (r.a + r.b) / revAll : 0) },
                      ]
                    : [
                        { c: 'var(--acc)', n: 'Mới', v: fTr(toTrieu(r.a)) },
                        { n: 'Tái tục', v: fTr(toTrieu(r.b)) },
                        { n: 'Tổng', v: fTr(toTrieu(r.a + r.b)) },
                      ],
              },
            }))}
          />
        )}
      </ChartCard>
      <ChartCard
        span="s6"
        h={h1}
        eb={`Học sinh mới theo ${hdLabel}`}
        title={hsTitle(d, hd)}
        ctl={<Seg label="Học sinh mới theo" options={HS_DIMS} value={hd} onChange={setHd} />}
        foot={`Tổng ${fN(d.totals.hs)} học sinh mới trong kỳ`}
      >
        {hs.length === 0 ? null : (
          <HBarsChart
            noCs
            lw={118} // allow-number: bề rộng cột tên (px), bản mẫu
            rows={hs.map((r) => ({
              name: r.name,
              v: r.v,
              lab: fN(r.v),
              color: r.unset ? 'var(--cmp)' : 'var(--acc)',
              tip: {
                title: r.name,
                rows: [
                  { c: 'var(--acc)', n: 'HS mới', v: fN(r.v) },
                  { n: 'Tỉ trọng', v: fP(d.totals.hs ? r.v / d.totals.hs : 0) },
                ],
              },
            }))}
          />
        )}
      </ChartCard>
      <ChartCard
        span="s7"
        h={h2}
        eb={`Doanh số tuyển mới theo nguồn, ${fN(labels.length)} tháng`}
        title={trendTitle(series, labels)}
      >
        {series.length === 0 ? null : (
          <LinesChart
            labels={labels}
            series={series.map((s, i) => ({
              name: s.name,
              values: s.values,
              color: LINE_COLORS[i] ?? 'var(--acc)',
            }))}
            yFmt={fTrAx}
            vFmt={fTr}
            yMin={0}
            lw={44} // allow-number: bề rộng trục (px), bản mẫu
            rw={142} // allow-number: bề rộng nhãn cuối đường (px), bản mẫu
          />
        )}
      </ChartCard>
      <ChartCard span="s5" h={h2} eb="Nguồn nào ra tiền" title={sourceTitle(table)}>
        {table.length === 0 ? null : (
          <div className="sc-wrap">
            <table className="sctbl">
              <thead>
                <tr>
                  <th>Nguồn</th>
                  <th className="num">Cơ hội</th>
                  <th className="num">HS mới</th>
                  <th className="num">Tỉ lệ chốt</th>
                  <th className="num">DS mỗi em</th>
                </tr>
              </thead>
              <tbody>
                {table.map((r) => (
                  <tr key={r.name}>
                    <td>{r.name}</td>
                    <td className="num">{fN(r.opps)}</td>
                    <td className="num">{fN(r.hs)}</td>
                    <td className="num">{r.rate == null ? '—' : fP(r.rate)}</td>
                    <td className="num">{r.perHs == null ? '—' : fTr(toTrieu(r.perHs))}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </ChartCard>
    </>
  );
}
