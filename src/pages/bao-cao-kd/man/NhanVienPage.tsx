// Màn «So sánh nhân viên» của Khối Kinh doanh (BC-5; anh duyệt bản mẫu 24/12, Q-175). Số từ app.report_staff_compare (mig 1089).
import { useEffect, useState } from 'react';
import { HBarsChart, ProgressChart } from '../charts/bars';
import { fN, fP, fTr, toTrieu } from '../charts/format';
import { ChartCard, Seg } from '../charts/parts';
import { rowHeight } from '../charts/rowHeight';
import { EmptyNote, ErrorCard, LoadingCard } from '../ReportState';
import { useReport } from '../reportContext';
import { KD_SCREENS, monthLabel } from '../reportNav';
import { useStaffCompare, type StaffCompare, type StaffCompareRow } from './nhan-vien/staffData';
import {
  KPIS,
  closeRate,
  closeTitle,
  kpiOf,
  progressRows,
  progressTitle,
  staffName,
  type KpiKey,
} from './nhan-vien/staffLogic';

const LABEL = KD_SCREENS.find((s) => s.key === 'nhan-vien')?.label ?? '';

export function NhanVienPage() {
  const { tier, month, branch, setBusy } = useReport();
  const q = useStaffCompare();
  useEffect(() => setBusy(q.isFetching), [q.isFetching, setBusy]);
  return (
    <>
      <div className="ph">
        <div>
          <h1>{LABEL}</h1>
          <div className="meta">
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
          <StaffCards d={q.data} />
        ) : tier === 't2' && branch == null ? null : (
          <LoadingCard />
        )}
      </div>
    </>
  );
}

/** Một ô «đạt / mục tiêu» của bảng tổng hợp, tô đỏ khi chậm rõ, vàng khi gần đạt (trạng thái do DB chấm). */
function Cell({ r, k }: { r: StaffCompareRow; k: KpiKey }) {
  const x = kpiOf(r, k);
  const cls = ['num', x.st === 'b' ? 'bt' : x.st === 'w' ? 'gt' : ''].filter(Boolean).join(' ');
  return <td className={cls}>{x.tgt ? `${x.val} / ${x.tgt}` : x.val}</td>;
}

function StaffCards({ d }: { d: StaffCompare }) {
  const { period, tier } = useReport();
  const [kpi, setKpi] = useState<KpiKey>('hs');
  const kpiLabel = KPIS.find((x) => x[0] === kpi)?.[1] ?? '';
  const prog = progressRows(d, kpi);
  const closeRows = d.staff.filter((r) => closeRate(r) != null);
  const avgClose = closeRate(d.total);
  // Thẻ trống: tiêu đề đã nói «Chưa có …», không thêm câu trống thứ hai; cả hàng trống thì thấp lại (Chat 15:48).
  const h1 = rowHeight(prog.length === 0 && closeRows.length === 0);
  return (
    <>
      <ChartCard
        span="s7"
        h={h1}
        eb="Đạt so mục tiêu tháng"
        title={progressTitle(prog, kpiLabel)}
        ctl={<Seg label="Chỉ số" options={KPIS} value={kpi} onChange={setKpi} />}
        foot={
          kpi === 'tl'
            ? 'Tỉ lệ tái tục không cộng dồn theo ngày nên không có vạch nhịp'
            : 'Vạch đứt: phần mục tiêu lẽ ra đạt đến hôm nay'
        }
      >
        {prog.length === 0 ? null : (
          <ProgressChart
            lw={138} // allow-number: bề rộng cột tên (px), bản mẫu
            rw={122} // allow-number: bề rộng chữ cuối thanh (px), bản mẫu
            pace={kpi === 'tl' ? 1 : period.pace}
            rows={prog.map(({ r, v }) => {
              const x = kpiOf(r, kpi);
              return {
                name: staffName(r),
                v,
                st: x.st,
                val: x.val,
                pct: `/ ${x.tgt}`,
                tip: {
                  title: staffName(r),
                  rows: [
                    { c: 'var(--acc)', n: 'Đạt', v: x.val },
                    { n: 'Mục tiêu', v: x.tgt },
                    { n: 'Tỉ lệ đạt', v: fP(v) },
                  ],
                },
              };
            })}
          />
        )}
      </ChartCard>
      <ChartCard
        span="s5"
        h={h1}
        eb="Tỉ lệ chốt sau test"
        title={closeTitle(d)}
        foot="Tách lỗi tư vấn khỏi lỗi thiếu khách"
      >
        {closeRows.length === 0 ? null : (
          <HBarsChart
            noCs
            lw={122} // allow-number: bề rộng cột tên (px), bản mẫu
            min={0}
            rows={closeRows.map((r) => ({
              name: staffName(r),
              v: closeRate(r) ?? 0,
              lab: fP(closeRate(r) ?? 0),
              color: 'var(--acc)',
              tip: {
                title: staffName(r),
                rows: [
                  { c: 'var(--acc)', n: 'Chốt / đã test', v: `${fN(r.closed)} / ${fN(r.tested)}` },
                ],
              },
            }))}
            refs={
              avgClose == null
                ? []
                : [{ v: avgClose, label: `Trung bình ${fP(avgClose)}`, cls: 'avg', bottom: true }]
            }
          />
        )}
      </ChartCard>
      <ChartCard
        span="s12"
        h="hauto"
        eb="Bảng tổng hợp"
        title="Mỗi nhân viên một dòng, đủ 4 mục tiêu"
        foot="Vàng: gần đạt. Đỏ: chậm rõ. Đạt / mục tiêu"
      >
        {d.staff.length === 0 ? (
          <EmptyNote />
        ) : (
          <div className="sc-wrap">
            <table className="sctbl">
              <thead>
                <tr>
                  <th>Nhân viên</th>
                  {KPIS.map(([k, l]) => (
                    <th key={k} className="num">
                      {l}
                    </th>
                  ))}
                  <th className="num">Tổng doanh số</th>
                  <th className="num">Cơ hội đang giữ</th>
                </tr>
              </thead>
              <tbody>
                {d.staff.map((r) => (
                  <tr key={r.key}>
                    <td>{staffName(r)}</td>
                    {KPIS.map(([k]) => (
                      <Cell key={k} r={r} k={k} />
                    ))}
                    <td className="num">{fTr(toTrieu(r.new + r.renew))}</td>
                    <td className="num">{fN(r.open)}</td>
                  </tr>
                ))}
              </tbody>
              <tfoot>
                <tr>
                  {/* Số của cả phạm vi (kể cả đơn, phiếu chưa giao ai), không phải cộng các dòng trên (mig 1089). */}
                  <td>{tier === 't1' ? 'Cả công ty' : 'Cả cơ sở'}</td>
                  {KPIS.map(([k]) => (
                    <Cell key={k} r={d.total} k={k} />
                  ))}
                  <td className="num">{fTr(toTrieu(d.total.new + d.total.renew))}</td>
                  <td className="num">{fN(d.total.open)}</td>
                </tr>
              </tfoot>
            </table>
          </div>
        )}
      </ChartCard>
    </>
  );
}
