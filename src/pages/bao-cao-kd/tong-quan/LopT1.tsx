// Phần «Lớp» của Tổng quan công ty (14.2, phần Code A), dựng theo scaleCard('all') và thẻ t1-fill của bản mẫu.
// Số từ app.report_business (T1, LOP, mig 918): QUY_MO_LOP (ảnh chụp ngày chốt), M16_LAP_DAY (số lớp nhóm theo mức).
// Thẻ «Số lớp cần chú ý» (t1-weak) chưa dựng: DB chưa trả số lớp chạm ngưỡng theo cơ sở ở Tầng 1 (ghi ở PR).
import { useState } from 'react';
import { useIntSetting } from '../../../lib/db';
import { Stack100Chart } from '../charts/bars';
import { fD, fN, mix } from '../charts/format';
import { ChartCard, Seg } from '../charts/parts';
import { useReport } from '../reportContext';
import type { Lop, ScaleDim, T1Section } from './taiTucLopData';
import { barWidth, byBranch, fPct, pick, scaleTitle } from './taiTucLopLogic';

/** Các chiều xem của Quy mô lớp ở Tầng 1, đúng thứ tự bản mẫu (Tầng 1 thêm Cơ sở). */
const DIMS: readonly (readonly [ScaleDim, string])[] = [
  ['branch', 'Cơ sở'],
  ['grade', 'Khối'],
  ['subject', 'Môn'],
  ['ctype', 'Loại lớp'],
  ['level', 'Trình độ'],
  ['mode', 'Hình thức'],
];

/** Sĩ số trung bình một chữ số lẻ, dấu phẩy («7,5»). */
const fSize = (v: number | null): string => (v == null ? '—' : fD(v, 1));

function ScaleCard({
  s,
  low,
  high,
}: {
  s: Lop['QUY_MO_LOP'];
  low: number | null;
  high: number | null;
}) {
  const [dim, setDim] = useState<ScaleDim>('grade');
  const rows = s.by_dim[dim] ?? [];
  const mx = Math.max(1, ...rows.map((r) => r.students));
  const fillCls = (f: number | null) =>
    f == null
      ? 'num mut'
      : low != null && f < low
        ? 'num bt'
        : high != null && f > high
          ? 'num gt'
          : 'num';
  return (
    <ChartCard
      span="s12"
      h="hauto"
      sec="lop"
      eb="Quy mô lớp · xem theo chiều"
      title={scaleTitle(rows)}
      tools={<Seg label="Xem theo" options={DIMS} value={dim} onChange={setDim} />}
      foot="Sĩ số TB và % lấp đầy chỉ tính lớp nhóm; kèm riêng và hàng theo hình thức hiện «—»"
    >
      <div className="sck">
        <div>
          <span>Lớp đang chạy</span>
          <b>{fN(s.value)}</b>
          <small>
            {fN(s.group_classes)} lớp nhóm · {fN(s.private_classes)} kèm riêng
          </small>
        </div>
        <div>
          <span>Học sinh trong lớp</span>
          <b>{fN(s.students)}</b>
          <small>một em học 2 lớp tính 2 lượt</small>
        </div>
        <div>
          <span>Sĩ số TB lớp nhóm</span>
          <b>{fSize(s.avg_size)}</b>
          <small>học sinh / lớp</small>
        </div>
        <div>
          <span>% lấp đầy lớp nhóm</span>
          <b>{s.fill_pct == null ? '—' : fPct(s.fill_pct)}</b>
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
            {rows.map((r) => (
              <tr key={r.key || r.label}>
                <td>{r.label}</td>
                <td className="num">{fN(r.classes)}</td>
                <td>
                  <div className="scb">
                    <i style={{ width: barWidth(r.students, mx) }} />
                    <span>{fN(r.students)}</span>
                  </div>
                </td>
                <td className="num">{fSize(r.avg_size)}</td>
                <td className={fillCls(r.fill_pct)}>
                  {r.fill_pct == null ? '—' : fPct(r.fill_pct)}
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
    </ChartCard>
  );
}

export function LopT1Cards({ lop }: { lop: T1Section<Lop> }) {
  const { branches } = useReport();
  const low = useIntSetting('bc_fill_low_pct');
  const high = useIntSetting('bc_fill_high_pct');
  const fill = byBranch(lop.metrics.M16_LAP_DAY.by_branch, branches);
  const total = (d: { VANG: number; VUA: number; DAY: number }) => d.VANG + d.VUA + d.DAY;
  const emptiest = pick(fill, (d) => (total(d) ? d.VANG / total(d) : null), 1);
  const notSet = fill.reduce((a, r) => a + r.d.CHUA_DAT, 0);
  const lowL = low != null ? `Dưới ${low}%` : 'Lớp vắng';
  const midL = low != null && high != null ? `${low}–${high}%` : 'Vừa';
  const highL = high != null ? `Trên ${high}%` : 'Lớp đầy';
  return (
    <>
      <ScaleCard s={lop.metrics.QUY_MO_LOP} low={low} high={high} />
      <ChartCard
        span="s6"
        sec="lop"
        eb="% lấp đầy lớp nhóm · số lớp theo mức"
        title={
          emptiest && emptiest.d.VANG > 0
            ? `${emptiest.branch.name} có ${fN(emptiest.d.VANG)} lớp ${lowL.toLowerCase()} sĩ số, nên xem gộp lớp`
            : 'Không cơ sở nào có lớp vắng'
        }
        foot={notSet > 0 ? `${fN(notSet)} lớp chưa đặt sĩ số tối đa, không vào ba mức` : undefined}
      >
        <Stack100Chart
          rows={fill.map((r) => {
            const parts = [r.d.VANG, r.d.VUA, r.d.DAY];
            return { cs: r.branch.slot, name: r.branch.name, parts, abs: parts };
          })}
          defs={[
            { name: lowL, color: () => 'var(--warn)', tc: '#0F172A' },
            { name: midL, color: () => mix('var(--brand)', 55), tc: 'var(--text)' }, // allow-number: độ đậm (%) chép từ bản mẫu
            { name: highL, color: () => 'var(--brand)', tc: 'var(--on-strong)' },
          ]}
        />
      </ChartCard>
    </>
  );
}
