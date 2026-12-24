// Màn Thu nợ (BC-1) của Khối Kinh doanh, dựng theo VW.no của bản mẫu «Báo cáo HMT · bản mẫu bổ sung 24/12» (anh duyệt 09:53 24/12).
// Số từ app.report_debt (mig 1077), một lần gọi; số còn phải thu khớp màn Công nợ (TC-13).
import { useEffect } from 'react';
import { Link } from 'react-router';
import { HBarsChart, StackColsChart } from '../charts/bars';
import { fMoney, fN, fP, fTrN, mix, sum, toTrieu } from '../charts/format';
import { ChartCard } from '../charts/parts';
import { rowHeight } from '../charts/rowHeight';
import { ErrorCard, LoadingCard } from '../ReportState';
import { branchLabel, useReport } from '../reportContext';
import {
  agingTitle,
  bandLabels,
  bandOwed,
  collectedTitle,
  gradeText,
  monthShort,
  overdueTone,
  staffName,
  staffParts,
  staffTitle,
} from './debtLogic';
import { receivableHref } from '../../thu-tien/treasuryFilters';
import { DEBT_BANDS, useDebtReport, type DebtBand, type DebtReport } from './useDebtReport';

/** Màu bốn nhóm tuổi nợ, chép từ bản mẫu (màu nhấn nhạt dần, nhóm lâu nhất màu xấu). */
const BAND_COLOR: Record<DebtBand, string> = {
  CHUA_DEN_HAN: mix('var(--acc)', 30), // allow-number: độ pha màu chép từ bản mẫu
  MOC_1: mix('var(--acc)', 62), // allow-number: độ pha màu chép từ bản mẫu
  MOC_2: 'var(--acc)',
  TREN_MOC_2: 'var(--bad)',
};
const BAND_TEXT: Record<DebtBand, string> = {
  CHUA_DEN_HAN: 'var(--text)',
  MOC_1: 'var(--text)',
  MOC_2: '#fff',
  TREN_MOC_2: '#fff',
};

export function DebtPage() {
  const { setBusy, tier, branch } = useReport();
  const q = useDebtReport();
  useEffect(() => setBusy(q.isFetching), [q.isFetching, setBusy]);
  const scope = tier === 't1' ? 'Toàn công ty' : branch ? branchLabel(branch) : 'Chưa chọn cơ sở';
  return (
    <>
      <div className="ph">
        <div>
          <h1>Thu nợ</h1>
          <div className="meta">
            {scope}, đến hết hôm nay. Số lấy từ màn Công nợ, bấm vào là mở đúng danh sách.
          </div>
        </div>
      </div>
      <div className="gd">
        {q.isError ? (
          <ErrorCard onRetry={() => void q.refetch()} />
        ) : q.data ? (
          <DebtCards r={q.data} />
        ) : tier === 't2' && branch == null ? null : (
          <LoadingCard />
        )}
      </div>
    </>
  );
}

function DebtCards({ r }: { r: DebtReport }) {
  const t = r.totals;
  // Bấm ô số mở Công nợ đã lọc sẵn: Chi tiết cơ sở thì theo cơ sở đang xem (Chat chốt 10:53 24/12).
  const branchCode = r.meta.tier === 'T2' ? (r.meta.branches[0]?.code ?? null) : null;
  const labels = bandLabels(r.meta.band_1_days, r.meta.band_2_days);
  const defs = DEBT_BANDS.map((b) => ({
    name: labels[b],
    color: () => BAND_COLOR[b],
    tc: BAND_TEXT[b],
  }));
  const owedAll = sum(r.aging.map((a) => a.owed));
  // Thẻ trống: tiêu đề đã nói «Chưa có …», không thêm câu trống thứ hai; cả hàng trống thì thấp lại (Chat 15:48).
  const h1 = rowHeight(owedAll <= 0 && r.by_staff.length === 0);
  // Ra soát 16:13: mọi tháng thu 0 thì không vẽ cột (trục 0..1 trông như có thang 1 triệu).
  const collectedAny = r.collected_months.some((m) => m.amount > 0);
  const h2 = rowHeight(!collectedAny && r.top_overdue.length === 0, 'h360');
  return (
    <>
      <div className="card s12 kk" style={{ padding: 0, height: 'auto' }}>
        <Link to={receivableHref({ branchCode })} className="kk-a">
          <span>Còn phải thu</span>
          <b>{fMoney(t.owed)}</b>
          <small>{fN(t.owed_students)} học sinh</small>
        </Link>
        <Link to={receivableHref({ branchCode, overdue: true })} className="kk-a">
          <span>Đã quá hạn</span>
          <b>{fMoney(t.overdue)}</b>
          <small className={t.overdue > 0 ? 'x' : ''}>
            {t.owed > 0 ? `${fP(t.overdue / t.owed)} số phải thu` : '—'}
          </small>
        </Link>
        <div>
          <span>Thu nợ được trong tháng</span>
          <b>{fMoney(t.collected)}</b>
          <small>
            {fN(t.collected_students)} học sinh, tháng trước {fMoney(t.collected_prev)}
          </small>
        </div>
        <div>
          <span>Thu đúng hạn</span>
          <b>{t.ontime_rate == null ? '—' : fP(t.ontime_rate)}</b>
          <small>tháng trước {t.ontime_rate_prev == null ? '—' : fP(t.ontime_rate_prev)}</small>
        </div>
      </div>

      <ChartCard span="s5" h={h1} eb="Nợ theo số ngày quá hạn" title={agingTitle(r)}>
        {owedAll > 0 ? (
          <HBarsChart
            noCs
            lw={104} // allow-number: bề rộng nhãn chép từ bản mẫu
            rw={50} // allow-number: bề rộng chữ số chép từ bản mẫu
            rows={DEBT_BANDS.map((b) => {
              const v = bandOwed(r, b);
              return {
                name: labels[b],
                v,
                lab: fMoney(v),
                color: BAND_COLOR[b],
                tip: {
                  title: labels[b],
                  rows: [
                    { c: BAND_COLOR[b], n: 'Còn nợ', v: fMoney(v) },
                    { n: 'Tỉ trọng', v: fP(v / owedAll) },
                  ],
                },
              };
            })}
          />
        ) : null}
      </ChartCard>

      <ChartCard
        span="s7"
        h={h1}
        eb="Nợ theo nhân viên phụ trách"
        title={staffTitle(r, staffName)}
        foot={r.by_staff.length > 0 ? 'Đơn vị: triệu đồng' : undefined}
      >
        {r.by_staff.length > 0 ? (
          <StackColsChart
            noCs
            cw={54} // allow-number: bề rộng cột chép từ bản mẫu
            fmt={fTrN}
            defs={defs}
            groups={r.by_staff.map((s) => ({
              name: staffName(s),
              parts: staffParts(s).map(toTrieu),
            }))}
          />
        ) : null}
      </ChartCard>

      <ChartCard
        span="s5"
        h={h2}
        eb={`Nợ thu được, ${r.collected_months.length} tháng`}
        title={collectedTitle(r.collected_months)}
        foot="Nợ thu được = tiền về cho các khoản đã quá hạn"
      >
        {collectedAny ? (
          <StackColsChart
            noCs
            legend={false}
            cw={34} // allow-number: bề rộng cột chép từ bản mẫu
            fmt={fTrN}
            defs={[{ name: 'Thu nợ', color: () => 'var(--acc)', tc: '#fff' }]}
            groups={r.collected_months.map((m) => ({
              name: monthShort(m.month),
              parts: [toTrieu(m.amount)],
            }))}
          />
        ) : null}
      </ChartCard>

      <ChartCard
        span="s7"
        h={h2}
        eb="Khoản cần gọi trước"
        title={
          r.top_overdue.length > 0
            ? `${r.top_overdue.length} khoản quá hạn lâu nhất`
            : 'Chưa có khoản nào quá hạn'
        }
      >
        {r.top_overdue.length > 0 ? (
          <div className="scx">
            <table className="t">
              <thead>
                <tr>
                  <th>Học sinh</th>
                  <th>Khối</th>
                  <th className="n">Còn nợ</th>
                  <th className="n">Quá hạn</th>
                  <th>Phụ trách</th>
                </tr>
              </thead>
              <tbody>
                {r.top_overdue.map((o) => (
                  <tr key={`${o.order_id}-${o.seq}`}>
                    <td>{o.student_code ?? o.order_code}</td>
                    <td>{gradeText(o.grade)}</td>
                    <td className="n">{fMoney(o.owed)}</td>
                    <td
                      className={`n ${overdueTone(o.overdue_days, r.meta.band_1_days, r.meta.band_2_days)}`}
                    >
                      {fN(o.overdue_days)} ngày
                    </td>
                    <td>{staffName(o)}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        ) : null}
      </ChartCard>
    </>
  );
}
