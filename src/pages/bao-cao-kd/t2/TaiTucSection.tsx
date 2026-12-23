// Phần «Tái tục & quy mô» của Chi tiết cơ sở (14.3), dựng theo renderT2 của bản mẫu; số từ app.report_business (T2, TAI_TUC, LOP; mig 918).
// Màn không tính lại số nghiệp vụ: chỉ đổi phần trăm sang tỉ lệ, sắp xếp, chọn câu kết luận từ số DB đã tính.
import { HBarsChart, StackColsChart, type StackDef } from '../charts/bars';
import { fMoney, fN, fP, mix, statusOf, sum } from '../charts/format';
import { LinesChart, SparkChart } from '../charts/lines';
import { ChartCard, DeltaPill } from '../charts/parts';
import { WaterfallChart, type WaterStep } from '../charts/shapes';
import {
  FLOW_IN,
  FLOW_OUT,
  gradeLabel,
  monthShort,
  pct01,
  pctCss,
  ratio,
  RENEW_ATTEND,
} from './t2Logic';
import { usePotentialMonths, type Lop, type Section, type TaiTuc } from './useT2Data';
import { EMPTY_TEXT } from '../stateText';

const DUE_DEFS: StackDef[] = [
  { name: 'Đã chốt', color: () => 'var(--acc)', tc: '#fff' },
  { name: 'Còn mở', color: () => mix('var(--acc)', 45), tc: 'var(--text)' }, // allow-number: phần trăm pha màu chép từ bản mẫu
  { name: 'Chưa có phiếu', color: () => 'var(--cmp)', tc: 'var(--text)' },
  { name: 'Mất', color: () => 'var(--bad)', tc: '#fff' },
];
const ONE_DEF: StackDef[] = [{ name: 'Học sinh rời', color: () => 'var(--acc)', tc: '#fff' }];

/** Trục thanh mục tiêu tới 110% (hoặc tới số đạt nếu vượt), như bản mẫu. */
const barMax = (r: number) => Math.max(1.1, r); // allow-number: trục thanh tới 110% như bản mẫu

const big = (v: string, side?: React.ReactNode) => (
  <div className="big">
    <span className="v">{v}</span>
    {side}
  </div>
);

/** Soi UX BC vòng hai dòng 5 (Chat 11:27): có DS tái tục (từ đơn) mà không có phiếu tái tục chốt nào thì tỉ lệ và DS mỗi phiếu
 *  không tính được; nói rõ lý do (đơn tái tục nạp không gắn phiếu), không ghi «—» hay «Chưa có dữ liệu». */
export const NO_TICKET_TEXT = 'Chưa tính được: đơn tái tục nạp chưa gắn phiếu tái tục';

export function TaiTucCards({
  tt,
  lop,
  renewRevenue,
}: {
  tt: Section<TaiTuc>;
  lop: Section<Lop> | undefined;
  /** DS tái tục của kỳ (phần Kết quả, M01: tái tục + tái tục ngoài). */
  renewRevenue?: number | undefined;
}) {
  const potMonths = usePotentialMonths();
  const m9 = tt.metrics.M09_PHIEU_DEN_LUOT;
  const m10 = tt.metrics.M10_TAI_TUC;
  const m11 = tt.metrics.M11_DS_MOI_PHIEU;
  const m12 = tt.metrics.M12_TIEM_NANG;
  const cur = m9.this_month;
  const nx = m9.next_month;
  const dueParts = (d: typeof cur) =>
    d ? [d.chot, d.open_cnt, d.no_ticket, d.lost] : [0, 0, 0, 0];
  const nextTotal = nx ? nx.chot + nx.lost + nx.open_cnt + nx.no_ticket : 0;
  const nextLab = monthShort(m9.next_month_start);

  const ttSeries = (m10.series ?? []).map((x) => ratio(x.value));
  const ttNow = ratio(m10.value);
  const ttSt = statusOf(m10.status);
  const recent = ttSeries.at(-1);
  const before = ttSeries.at(-4); // allow-number: so với ba tháng trước, như bản mẫu
  const falling = recent != null && before != null && recent < before;

  const dsp = m11.value;
  const noTicket = (renewRevenue ?? 0) > 0 && dsp == null;
  const dspSeries = (m11.series ?? []).map((x) => x.value ?? 0);

  const pot = m12.value;
  const tgt = m12.target;
  const potPct = tgt ? pot / tgt : null;
  const d12 = m12.detail;

  const att = (m10.by_dim.attendance ?? []).filter((r) => r.n);
  const reasons = (m10.by_dim.reason ?? []).filter((r) => r.value);
  const lostAll = sum(reasons.map((r) => r.value ?? 0));

  return (
    <>
      <ChartCard
        span="s4"
        sec="taituc"
        eb="Phiếu đến lượt · tháng này và tháng sau"
        title={`Tháng này còn ${fN(cur?.open_cnt ?? 0)} phiếu mở, ${fN(cur?.no_ticket ?? 0)} em chưa có phiếu; ${nextLab} có ${fN(nextTotal)} phiếu đến lượt`}
        foot="Biết khối lượng tháng sau để dồn người"
      >
        <StackColsChart
          noCs
          defs={DUE_DEFS}
          groups={[
            { name: monthShort(m9.month), parts: dueParts(cur) },
            { name: nextLab, parts: dueParts(nx) },
          ]}
        />
      </ChartCard>
      <ChartCard
        span="s4"
        sec="taituc"
        bad={ttSt === 'b'}
        eb="Tỉ lệ tái tục 12 tháng"
        title={
          ttNow == null
            ? noTicket
              ? NO_TICKET_TEXT
              : EMPTY_TEXT
            : ttSt === 'b'
              ? `Tái tục ${fP(ttNow)}, dưới ngưỡng${falling ? ' và đang giảm' : ''}`
              : `Tái tục ${fP(ttNow)}${falling ? ', đang giảm' : ''}`
        }
        foot="Phiếu dừng học không tính vào tỉ lệ; phiếu quá hạn tính là mất"
      >
        <LinesChart
          labels={(m10.series ?? []).map((x) => monthShort(x.month))}
          series={[{ name: 'Tái tục', values: ttSeries, color: 'var(--acc)', area: true }]}
          refs={m10.system_avg == null ? [] : [{ v: pct01(m10.system_avg), label: 'TB hệ thống' }]}
          yFmt={(v) => fP(v)}
          vFmt={(v) => fP(v, 1)}
          yMin={0}
          endLabels={false}
        />
      </ChartCard>
      <ChartCard
        span="s4"
        sec="taituc"
        eb="Doanh số trên mỗi phiếu chốt"
        {...(noTicket ? { title: NO_TICKET_TEXT } : {})}
        foot="Gói tái tục lớn hơn thì số này tăng"
      >
        {big(
          dsp == null ? '—' : fMoney(dsp),
          <>
            {dsp != null && <DeltaPill cur={dsp} prev={m11.cmp} />}
            {m11.system_avg != null && (
              <span className="mut" style={{ fontSize: 12 }}>
                TB hệ thống {fMoney(m11.system_avg)}
              </span>
            )}
          </>,
        )}
        <SparkChart
          values={dspSeries}
          color="var(--acc)"
          fmt={fMoney}
          labels={(m11.series ?? []).map((x) => monthShort(x.month))}
          style={{ marginTop: 12 }}
        />
      </ChartCard>
      <ChartCard
        span="s4"
        sec="taituc"
        bad={statusOf(m12.status) === 'b'}
        eb={`Tái tục tiềm năng ${nextLab}`}
        title={
          tgt == null
            ? 'Cơ sở chưa có mục tiêu tái tục tháng sau'
            : pot < tgt
              ? `Tháng sau thiếu ${fMoney(tgt - pot)} tái tục so mục tiêu`
              : 'Tháng sau đủ mục tiêu tái tục'
        }
        foot={
          d12.note === 'DUNG_TI_LE_HE_THONG'
            ? // Soi UX BC vòng hai dòng 5 (b): tỉ lệ và DS mỗi phiếu lấy của toàn hệ thống N tháng trước tháng này (bckd_e_potential),
              // khác «TB hệ thống» của ô DS mỗi phiếu chốt (chính kỳ này).
              `Chưa đủ phiếu gần đây: dùng tỉ lệ và DS mỗi phiếu chốt của toàn hệ thống${potMonths.data ? ` ${fN(potMonths.data)} tháng trước` : ''}`
            : 'Đã chốt trước + phiếu còn mở × tỉ lệ tái tục × DS mỗi phiếu chốt'
        }
      >
        {big(
          fMoney(pot),
          tgt != null && (
            <span style={{ fontSize: 13, color: 'var(--text-2)' }}>/ {fMoney(tgt)} mục tiêu</span>
          ),
        )}
        {potPct != null && (
          <div className="bul" style={{ marginTop: 16, height: 10 }}>
            <i className="f" style={{ width: pctCss(Math.min(1, potPct / barMax(potPct))) }} />
            <i className="tg" style={{ left: `calc(${pctCss(1 / barMax(potPct))} - 1px)` }} />
          </div>
        )}
        <div className="k-b" style={{ marginTop: 10 }}>
          <span>Đã chốt trước {fMoney(d12.secured)}</span>
          <span>
            {fN(d12.due_open)} phiếu × {d12.rate == null ? '—' : fP(pct01(d12.rate))} ×{' '}
            {d12.per_ticket == null ? '—' : fMoney(d12.per_ticket)}
          </span>
        </div>
      </ChartCard>
      <ChartCard
        span="s4"
        sec="taituc"
        eb="Tỉ lệ tái tục theo nhóm chuyên cần"
        title={attTitle(att)}
        foot="Đây là chỗ nối chất lượng lớp với tiền"
      >
        <HBarsChart
          noCs
          lw={130} // allow-number: bề rộng cột tên (px)
          rows={RENEW_ATTEND.flatMap(([key, name], i) => {
            const r = att.find((x) => x.key === key);
            if (!r || r.value == null) return [];
            const v = pct01(r.value);
            return [
              {
                name,
                v,
                lab: fP(v),
                color: mix('var(--acc)', [100, 70, 40, 25][i] ?? 25), // allow-number: phần trăm pha màu chép từ bản mẫu
                tip: {
                  title: name,
                  rows: [
                    { n: 'Tái tục', v: fP(v, 1) },
                    { n: 'Số phiếu', v: fN(r.n ?? 0) },
                  ],
                },
              },
            ];
          })}
        />
      </ChartCard>
      <ChartCard
        span="s4"
        sec="taituc"
        eb="Lý do không tái tục"
        title={
          reasons[0] && lostAll
            ? `Mất nhiều nhất vì «${(reasons[0].name ?? reasons[0].key).toLowerCase()}»: ${fP((reasons[0].value ?? 0) / lostAll)} phiếu mất`
            : EMPTY_TEXT
        }
        foot="Phiếu quá hạn chưa chốt tính là mất"
      >
        <HBarsChart
          noCs
          lw={180} // allow-number: bề rộng cột tên (px), đủ tên lý do dài như bản mẫu
          rows={reasons.map((r) => ({
            name: r.name ?? r.key,
            v: r.value ?? 0,
            lab: fN(r.value ?? 0),
            color: 'var(--acc)',
            tip: { title: r.name ?? r.key, rows: [{ n: 'Phiếu mất', v: fN(r.value ?? 0) }] },
          }))}
        />
      </ChartCard>
      {lop && <QuyMoCards lop={lop} />}
    </>
  );
}

function attTitle(att: { key: string; value: number | null }[]): string {
  const good = att.find((r) => r.key === 'TOT')?.value;
  const bad = att.find((r) => r.key === 'XAU')?.value;
  if (good == null || bad == null) return 'Chưa đủ phiếu để so theo nhóm chuyên cần';
  return `Học sinh chuyên cần thấp tái tục ${fP(pct01(bad))}, nhóm chăm ${fP(pct01(good))}`;
}

/** Thác nước, rời theo số tháng, chuyên cần: nửa sau của phần Tái tục & quy mô (số từ phần LOP của DB). */
function QuyMoCards({ lop }: { lop: Section<Lop> }) {
  const m13 = lop.metrics.M13_DANG_HOC;
  const m14 = lop.metrics.M14_TI_LE_ROI;
  const m15 = lop.metrics.M15_CHUYEN_CAN;
  const ins = FLOW_IN.map(([k, name]) => ({ name, v: m13.flow.in[k] ?? 0 })).filter((x) => x.v);
  const outs = FLOW_OUT.map(([k, name]) => ({ k, name, v: m13.flow.out[k] ?? 0 })).filter(
    (x) => x.v,
  );
  const steps: WaterStep[] = [
    { name: 'Đầu kỳ', v: m13.start, t: 's' },
    ...ins.map((x) => ({ name: x.name, v: x.v, t: 'i' as const })),
    ...outs.map((x) => ({ name: x.name, v: x.v, t: 'o' as const })),
    { name: 'Cuối kỳ', v: m13.value, t: 'e' },
  ];
  const net = m13.value - m13.start;
  const topOut = outs.filter((x) => x.k !== 'HET_GIO').sort((a, b) => b.v - a.v)[0];
  const dropSt = statusOf(m14.status);

  const tenure = m14.by_dim.tenure ?? [];
  const tenureAll = sum(tenure.map((r) => r.value ?? 0));
  const first = tenure[0];
  const firstShare = first && tenureAll ? (first.value ?? 0) / tenureAll : null;

  const weeks = m15.series ?? [];
  const ccSt = statusOf(m15.status);
  const cc = ratio(m15.value);
  const byGrade = (m15.by_dim?.grade ?? []).filter((r) => r.value != null);
  const worstGrade = byGrade.slice().sort((a, b) => (a.value ?? 0) - (b.value ?? 0))[0];

  return (
    <>
      <ChartCard
        span="s8"
        h="h360"
        sec="taituc"
        bad={dropSt === 'b'}
        eb="Thác nước học sinh đang học"
        title={`${net >= 0 ? 'Tăng' : 'Giảm'} ròng ${fN(Math.abs(net))} học sinh${topOut ? `; ngoài hết giờ, rời nhiều nhất vì «${topOut.name.toLowerCase()}» (${fN(topOut.v)})` : ''}`}
        tools={
          <span className={`pill ${net >= 0 ? 'g' : 'b'}`}>
            {net >= 0 ? '▲ +' : '▼ −'}
            {fN(Math.abs(net))} ròng
          </span>
        }
        foot={`Dừng giữa chừng ${m14.dropout == null ? '—' : fP(pct01(m14.dropout), 1)}`}
      >
        <WaterfallChart steps={steps} />
      </ChartCard>
      <ChartCard
        span="s4"
        h="h360"
        sec="taituc"
        eb="Học sinh rời theo số tháng đã học"
        title={
          first && firstShare != null
            ? `${fP(firstShare)} học sinh rời khi mới học ${first.key} tháng`
            : EMPTY_TEXT
        }
        foot="Tính mọi lý do rời trong kỳ"
      >
        {/* Không có em rời: câu «chưa có dữ liệu» đã ở dòng tiêu đề, thân thẻ để trống (lỗi soi staging 22/12: câu hiện hai lần). */}
        {tenureAll === 0 ? null : (
          <StackColsChart
            noCs
            legend={false}
            lw={26} // allow-number: hình học (px) chép từ bản mẫu
            cw={26} // allow-number: hình học (px) chép từ bản mẫu
            defs={ONE_DEF}
            groups={tenure.map((r) => ({ name: r.key, parts: [r.value ?? 0] }))}
          />
        )}
      </ChartCard>
      <ChartCard
        span="s8"
        sec="taituc"
        bad={ccSt === 'b'}
        eb="Chuyên cần theo tuần"
        title={
          cc == null
            ? EMPTY_TEXT
            : ccSt === 'b'
              ? `Chuyên cần cả kỳ ${fP(cc, 1)}, dưới ngưỡng cơ sở`
              : `Chuyên cần cả kỳ ${fP(cc, 1)}`
        }
        foot="Số ở tiêu đề tính cả kỳ · điểm cuối đường là tuần cuối · giảm thì 1–2 tháng sau tái tục giảm"
      >
        {/* Không có tuần nào có số: thân thẻ để trống (lỗi soi staging 22/12: chỉ có vạch TB hệ thống nên trục 93%–193%). */}
        {weeks.every((w) => w.value == null) ? null : (
          <LinesChart
            labels={weeks.map((w) => `${w.week.slice(8, 10)}/${w.week.slice(5, 7)}`)}
            series={[
              {
                name: 'Chuyên cần',
                values: weeks.map((w) => ratio(w.value)),
                color: 'var(--acc)',
                area: true,
              },
            ]}
            refs={
              m15.system_avg == null ? [] : [{ v: pct01(m15.system_avg), label: 'TB hệ thống' }]
            }
            yFmt={(v) => fP(v)}
            vFmt={(v) => fP(v, 1)}
            endLabels={false}
          />
        )}
      </ChartCard>
      <ChartCard
        span="s4"
        sec="taituc"
        eb="Chuyên cần theo khối"
        title={
          worstGrade?.value != null
            ? `${gradeLabel(worstGrade.key)} đi học ít nhất: ${fP(pct01(worstGrade.value))}`
            : EMPTY_TEXT
        }
        foot="Khối chuyên cần thấp: họp với giáo viên"
      >
        <HBarsChart
          noCs
          lw={80} // allow-number: bề rộng cột tên (px)
          rows={byGrade.map((r) => {
            const v = pct01(r.value ?? 0);
            return {
              name: gradeLabel(r.key),
              v,
              lab: fP(v),
              color: 'var(--acc)',
              tip: {
                title: gradeLabel(r.key),
                rows: [
                  { n: 'Chuyên cần', v: fP(v, 1) },
                  { n: 'Lượt điểm danh', v: fN(r.n ?? 0) },
                ],
              },
            };
          })}
        />
      </ChartCard>
    </>
  );
}
