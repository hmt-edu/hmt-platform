// Màn «Tái tục, xem trước T+2» của Khối Kinh doanh (bản mẫu 24/12 anh duyệt, VW.tt; Chat 11:40 chốt màn riêng).
// Một lần gọi app.report_renew_preview (mig 1088): 12 tháng + 2 tháng tới, bảng tái tục sớm theo nhân viên phụ trách phiếu.
// Bộ lọc dùng chung của khung (useReport): chạy ở Tổng quan công ty (mọi cơ sở, cộng dồn) và Chi tiết cơ sở (một cơ sở);
// kỳ quyết định tháng của cột màu nhấn và hai tháng tới.
import { useEffect } from 'react';
import { ChartCard, Legend } from '../charts/parts';
import { fN, fP, mix } from '../charts/format';
import { useReport } from '../reportContext';
import { monthLabel } from '../reportNav';
import { ErrorCard, LoadingCard } from '../ReportState';
import { EMPTY_TEXT } from '../stateText';
import { RenewBarsChart } from './tai-tuc/RenewBarsChart';
import {
  chartTitle,
  futurePoints,
  monthTag,
  pct01,
  staffCell,
  staffTitle,
  type RenewPoint,
  type RenewPreview,
} from './tai-tuc/renewPreview';
import { useRenewPreview } from './tai-tuc/useRenewPreview';

/** Chữ thẻ «Cách tính», chép từ bản mẫu (cỡ 13,5, dòng 21). */
const NOTE_STYLE = { fontSize: 13.5, lineHeight: '21px', color: 'var(--text-2)', marginTop: 8 }; // allow-number: cỡ chữ chép từ bản mẫu

/** Chưa có người phụ trách: em đến lượt chưa có phiếu, hoặc phiếu chưa giao ai. */
const NO_OWNER = 'Chưa có phiếu hoặc chưa giao';

export function TaiTucPage() {
  const { month, branch, tier, setBusy } = useReport();
  const q = useRenewPreview();
  // Báo khung đang tải (thanh tải, dòng «Số liệu tới hh:mm» như 5 màn kia; soi local 24/12, Chat 00:04).
  useEffect(() => setBusy(q.isFetching), [q.isFetching, setBusy]);
  useEffect(() => () => setBusy(false), [setBusy]);
  const d = q.data;
  const fut = d ? futurePoints(d) : [];
  return (
    <>
      <div className="ph">
        <div>
          <h1>Tái tục, có xem trước 2 tháng</h1>
          <div className="meta">
            {[tier === 't1' ? 'Toàn công ty' : branch?.name, monthLabel(month)]
              .filter(Boolean)
              .join(' · ')}
            {fut.length > 0 && '. Hai cột cuối là hai tháng tới: số em đã đóng tiếp trước hạn.'}
          </div>
        </div>
      </div>
      <div className="gd">
        {q.isError ? (
          <ErrorCard onRetry={() => void q.refetch()} />
        ) : tier === 't2' && branch == null ? null : !d ? (
          <LoadingCard />
        ) : (
          <Body d={d} fut={fut} />
        )}
      </div>
    </>
  );
}

function Body({ d, fut }: { d: RenewPreview; fut: RenewPoint[] }) {
  const toYear = d.to.slice(0, 4);
  const threshold = d.threshold_pct == null ? null : d.threshold_pct / 100; // allow-number: đổi % sang tỉ lệ
  // Thư code-e 16:20, Chat 16:41: kỳ không có số thì chỉ ghi «Chưa có dữ liệu», không vẽ trục, cột 0/0, chú giải.
  const hasData = d.series.some((p) => p.due > 0);
  return (
    <>
      <ChartCard
        span="s12"
        h={hasData ? 'h360' : 'hauto'}
        eb={fut.length > 0 ? 'Tỉ lệ tái tục 12 tháng và 2 tháng tới' : 'Tỉ lệ tái tục 12 tháng'}
        title={chartTitle(d) ?? (hasData ? undefined : EMPTY_TEXT)}
        tools={
          hasData && (
            <Legend
              items={[
                { label: 'Đã qua', color: mix('var(--acc)', 60) }, // allow-number: phần trăm pha màu chép từ bản mẫu
                { label: 'Kỳ đang xem', color: 'var(--acc)' },
                ...(fut.length > 0 ? [{ label: 'Chưa tới', kind: 'dash' as const }] : []),
              ]}
            />
          )
        }
        foot={
          hasData
            ? `Số dưới mỗi cột: đã chốt / đến lượt.${
                d.threshold_pct == null ? '' : ` Vạch đứt là ngưỡng ${fN(d.threshold_pct)}%.`
              }${fut.length > 0 ? ' Hai tháng tới không chấm đạt hay chưa đạt vì chưa hết hạn.' : ''}`
            : undefined
        }
      >
        {hasData && <RenewBarsChart points={d.series} toYear={toYear} threshold={threshold} />}
      </ChartCard>
      {fut.length > 0 && <StaffCard d={d} fut={fut} toYear={toYear} />}
      <ChartCard
        span="s5"
        h="hauto"
        eb="Cách tính"
        title="Mỗi em chỉ tính vào tháng em ấy đến lượt"
      >
        <p style={NOTE_STYLE}>
          Ví dụ: một em dự kiến hết giờ vào tháng sau, phụ huynh đã đóng tiếp ngay trong tháng này.
        </p>
        <p style={NOTE_STYLE}>
          Tỉ lệ tái tục: tính vào <b>tháng sau</b>, cột «tái tục sớm».
          <br />
          Doanh số tái tục: tính vào <b>tháng này</b>, vì tiền về tháng này.
        </p>
      </ChartCard>
    </>
  );
}

function StaffCard({ d, fut, toYear }: { d: RenewPreview; fut: RenewPoint[]; toYear: string }) {
  const tags = fut.map((p) => monthTag(p.month, toYear));
  const rate = (chot: number, due: number) => (due > 0 ? fP(chot / due) : '—');
  return (
    <ChartCard
      span="s7"
      h="hauto"
      eb="Tái tục sớm theo nhân viên"
      title={staffTitle(d) ?? (d.staff.length === 0 ? EMPTY_TEXT : undefined)}
      foot={
        d.staff.length === 0
          ? undefined
          : `Mỗi dòng là người phụ trách phiếu tái tục; cộng các dòng bằng số của ${d.tier === 'T1' ? 'cả công ty' : 'cơ sở'}`
      }
    >
      {/* Thư code-e 16:20: không có dòng nào thì không hiện dòng tổng 0. */}
      {d.staff.length > 0 && (
        <div className="tw">
          <table className="tb" style={{ minWidth: 0 }}>
            <thead>
              <tr>
                <th>Nhân viên</th>
                {tags.map((t) => (
                  <FutureHeads key={t} tag={t} />
                ))}
              </tr>
            </thead>
            <tbody>
              {d.staff.map((r) => (
                <tr key={r.owner_id ?? 'none'}>
                  <td>{r.no_ticket || !r.name ? NO_OWNER : r.name}</td>
                  {fut.map((p) => {
                    const c = staffCell(r, p.month);
                    return (
                      <FutureCells
                        key={p.month}
                        due={c.due}
                        chot={c.chot}
                        rate={rate(c.chot, c.due)}
                      />
                    );
                  })}
                </tr>
              ))}
            </tbody>
            <tfoot>
              <tr>
                <td>
                  <b>{d.tier === 'T1' ? 'Cả công ty' : 'Cả cơ sở'}</b>
                </td>
                {fut.map((p) => (
                  <FutureCells
                    key={p.month}
                    due={p.due}
                    chot={p.chot}
                    rate={p.value == null ? '—' : fP(pct01(p.value) ?? 0)}
                    bold
                  />
                ))}
              </tr>
            </tfoot>
          </table>
        </div>
      )}
    </ChartCard>
  );
}

function FutureHeads({ tag }: { tag: string }) {
  return (
    <>
      <th className="r">{tag} đến lượt</th>
      <th className="r">Đã chốt sớm</th>
      <th className="r">Tỉ lệ</th>
    </>
  );
}

function FutureCells({
  due,
  chot,
  rate,
  bold = false,
}: {
  due: number;
  chot: number;
  rate: string;
  bold?: boolean;
}) {
  const W = bold ? 'b' : 'span';
  return (
    <>
      <td className="r">
        <W>{fN(due)}</W>
      </td>
      <td className="r">
        <W>{fN(chot)}</W>
      </td>
      <td className="r">
        <W>{rate}</W>
      </td>
    </>
  );
}
