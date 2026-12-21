// Phần «Tái tục & quy mô» của Tổng quan công ty (14.2, phần Code A), dựng theo renderT1 của bản mẫu (thẻ t1-phieu … t1-cc).
// Số từ app.report_business (T1, TAI_TUC và LOP, mig 918). Đường 12 tháng / 12 tuần: DB chỉ trả chuỗi toàn hệ thống,
// nên vẽ một đường hệ thống thay vì mỗi cơ sở một đường như bản mẫu (ghi ở PR).
import type { ReactNode } from 'react';
import { useIntSetting } from '../../../lib/db';
import { HBarsChart, ProgressChart, StackColsChart } from '../charts/bars';
import { csColor, fMoney, fN, fP, mix, statusOf } from '../charts/format';
import { LinesChart } from '../charts/lines';
import { ChartCard } from '../charts/parts';
import { useReport } from '../reportContext';
import { monthLabel, monthShort, shiftMonth } from '../reportNav';
import type { Lop, T1Section, TaiTuc } from './taiTucLopData';
import {
  byBranch,
  fPct,
  monthLabels,
  pick,
  ratio,
  signed,
  toRatio,
  weekLabel,
} from './taiTucLopLogic';

/** Hai ô cạnh nhau trong một thẻ (bản mẫu: .panes, ô sau có vạch ngăn). */
export function Panes({ panes }: { panes: { title: string; flex?: number; body: ReactNode }[] }) {
  return (
    <div className="plot">
      <div className="panes">
        {panes.map((p, i) => (
          <div
            key={p.title}
            className={i ? 'vsep' : undefined}
            style={{ ...(i ? { paddingLeft: 28 } : {}), ...(p.flex ? { flex: p.flex } : {}) }} // allow-number: khoảng cách (px) chép từ bản mẫu
          >
            <div className="pt">{p.title}</div>
            <div className="pp">{p.body}</div>
          </div>
        ))}
      </div>
    </div>
  );
}

/** Đường toàn hệ thống (màu nhấn) cho chuỗi 12 tháng hay 12 tuần. */
const systemLine = (values: (number | null)[]) => [
  { name: 'Toàn hệ thống', values, color: 'var(--brand)' },
];

export function TaiTucT1Cards({
  tt,
  lop,
}: {
  tt: T1Section<TaiTuc>;
  lop: T1Section<Lop> | undefined;
}) {
  const { branches, month } = useReport();
  const renewBad = useIntSetting('bc_renew_bad_pct');
  const attendGood = useIntSetting('bc_attend_good_pct');
  const attendBad = useIntSetting('bc_attend_bad_pct');
  const dropoutBad = useIntSetting('bc_dropout_bad_pct');
  const m = tt.metrics;
  const n = branches.length;
  const monthName = monthShort(month);
  const next = shiftMonth(month, 1);

  // t1-phieu: Đã chốt / Còn mở (gồm chưa có phiếu) / Mất; dừng học không vào tỉ lệ (Q-84) nên chỉ hiện trong chú thích.
  const due = byBranch(m.M09_PHIEU_DEN_LUOT.by_branch, branches);
  const lostMost = pick(due, (d) => d.this_month?.lost ?? 0, 1);
  const stopped = due.reduce((a, r) => a + (r.d.this_month?.stopped ?? 0), 0);

  // t1-tt: tỉ lệ tái tục theo cơ sở (DB chấm trạng thái) + đường 12 tháng toàn hệ thống.
  const renew = byBranch(m.M10_TAI_TUC.by_branch, branches);
  const renewLow = pick(renew, (d) => d.value, -1);
  const renewSeries = m.M10_TAI_TUC.series ?? [];
  const renewRef = renewBad != null ? [{ v: toRatio(renewBad), label: `Ngưỡng ${renewBad}%` }] : [];

  // t1-dsp: tiền mỗi phiếu chốt; vạch TB = số toàn hệ thống của DB.
  const dsp = byBranch(m.M11_DS_MOI_PHIEU.by_branch, branches);
  const dspLow = pick(dsp, (d) => d.value, -1);
  const dspAvg = m.M11_DS_MOI_PHIEU.value;

  // t1-next: tái tục tiềm năng tháng sau so mục tiêu DS_TAI_TUC; cơ sở chưa có mục tiêu thì không có thanh.
  const pot = byBranch(m.M12_TIEM_NANG.by_branch, branches);
  const potShare = (d: { value: number; target: number | null }) =>
    d.target ? d.value / d.target : null;
  const potLow = pick(pot, potShare, -1);

  const cards: ReactNode[] = [
    <ChartCard
      key="phieu"
      span="s4"
      sec="taituc"
      eb="Phiếu đến lượt tháng này"
      title={
        lostMost && (lostMost.d.this_month?.lost ?? 0) > 0
          ? `${lostMost.branch.name} đã mất ${fN(lostMost.d.this_month?.lost ?? 0)} phiếu, nhiều nhất hệ thống`
          : 'Chưa có phiếu nào mất trong tháng'
      }
      foot={
        stopped > 0
          ? `${fN(stopped)} phiếu đóng do học sinh dừng học, không tính vào tỉ lệ`
          : undefined
      }
    >
      <StackColsChart
        groups={due.map((r) => ({
          cs: r.branch.slot,
          name: r.branch.code,
          parts: [
            r.d.this_month?.chot ?? 0,
            (r.d.this_month?.open_cnt ?? 0) + (r.d.this_month?.no_ticket ?? 0),
            r.d.this_month?.lost ?? 0,
          ],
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
          }, // allow-number: độ đậm (%) chép từ bản mẫu
          { name: 'Mất', color: () => 'var(--cmp)', tc: 'var(--text)' },
        ]}
        cw={34} // allow-number: hình học (px) chép từ bản mẫu
      />
    </ChartCard>,
    <ChartCard
      key="tt"
      span="s8"
      sec="taituc"
      bad={statusOf(renewLow?.d.status) === 'b'}
      eb={renewBad != null ? `Tỉ lệ tái tục · ngưỡng ${renewBad}%` : 'Tỉ lệ tái tục'}
      title={
        renewLow && renewLow.d.value != null
          ? `${renewLow.branch.name} tái tục ${fPct(renewLow.d.value)}${statusOf(renewLow.d.status) === 'b' ? ', dưới ngưỡng' : ''}, thấp nhất hệ thống`
          : 'Chưa có phiếu kết thúc trong kỳ'
      }
      foot="Không tính phiếu đóng do học sinh dừng học; phiếu quá hạn còn mở tính là mất"
    >
      <Panes
        panes={[
          {
            title: `${monthName} · ${n} cơ sở`,
            flex: 0.85, // allow-number: tỉ lệ khung chép từ bản mẫu
            body: (
              <HBarsChart
                rows={renew.map((r) => ({
                  cs: r.branch.slot,
                  name: r.branch.code,
                  v: ratio(r.d.value) ?? 0,
                  lab: r.d.value == null ? '—' : fPct(r.d.value),
                  st: statusOf(r.d.status),
                  tip: {
                    title: r.branch.name,
                    rows: [
                      {
                        c: csColor(r.branch.slot),
                        n: 'Tỉ lệ tái tục',
                        v: r.d.value == null ? '—' : fPct(r.d.value),
                      },
                      { n: 'Số phiếu kết thúc', v: fN(r.d.n) },
                    ],
                  },
                }))}
                refs={renewRef}
                lw={52} // allow-number: hình học (px) chép từ bản mẫu
                rw={44} // allow-number: hình học (px) chép từ bản mẫu
                min={0}
              />
            ),
          },
          {
            title: '12 tháng · toàn hệ thống',
            flex: 1.15, // allow-number: tỉ lệ khung chép từ bản mẫu
            body: (
              <LinesChart
                labels={monthLabels(renewSeries)}
                series={systemLine(renewSeries.map((p) => ratio(p.value)))}
                refs={renewRef}
                yFmt={(v) => fP(v)}
                vFmt={(v) => fP(v)}
                xEvery={2}
                rw={76} // allow-number: hình học (px) chép từ bản mẫu
                lw={36} // allow-number: hình học (px) chép từ bản mẫu
              />
            ),
          },
        ]}
      />
    </ChartCard>,
    <ChartCard
      key="dsp"
      span="s4"
      sec="taituc"
      eb="Doanh số trên mỗi phiếu chốt"
      title={
        dspLow && dspLow.d.value != null
          ? `${dspLow.branch.name} bán gói tái tục nhỏ nhất: ${fMoney(dspLow.d.value)} mỗi phiếu`
          : 'Chưa có phiếu chốt trong kỳ'
      }
    >
      <HBarsChart
        rows={dsp.map((r) => ({
          cs: r.branch.slot,
          name: r.branch.code,
          v: r.d.value ?? 0,
          lab: r.d.value == null ? '—' : fMoney(r.d.value),
          tip: {
            title: r.branch.name,
            rows: [
              {
                c: csColor(r.branch.slot),
                n: 'DS / phiếu chốt',
                v: r.d.value == null ? '—' : fMoney(r.d.value),
              },
              { n: 'Số phiếu chốt', v: fN(r.d.n ?? 0) },
              ...(dspAvg != null ? [{ n: 'TB hệ thống', v: fMoney(dspAvg) }] : []),
            ],
          },
        }))}
        refs={
          dspAvg != null
            ? [{ v: dspAvg, label: `TB ${fMoney(dspAvg)}`, cls: 'avg', bottom: true }]
            : []
        }
        lw={52} // allow-number: hình học (px) chép từ bản mẫu
        min={0}
      />
    </ChartCard>,
    <ChartCard
      key="next"
      span="s4"
      sec="taituc"
      bad={statusOf(m.M12_TIEM_NANG.status) === 'b'}
      eb={`Tái tục tiềm năng ${monthLabel(next).toLowerCase()} so mục tiêu`}
      title={(() => {
        const s = potLow ? potShare(potLow.d) : null;
        return potLow && s != null
          ? `${potLow.branch.name} chỉ có ${fP(s)} mục tiêu tái tục tháng sau`
          : 'Chưa có mục tiêu tái tục tháng sau';
      })()}
      foot="Thiếu so mục tiêu thì bù bằng tuyển mới"
    >
      <ProgressChart
        rows={pot.flatMap((r) => {
          const s = potShare(r.d);
          if (s == null || r.d.target == null) return [];
          const short = r.d.target - r.d.value;
          return [
            {
              cs: r.branch.slot,
              name: r.branch.code,
              v: s,
              st: null,
              val: fMoney(r.d.value),
              pct: fP(s),
              tip: {
                title: `${r.branch.name} · ${monthShort(next)}`,
                rows: [
                  { c: csColor(r.branch.slot), n: 'Tiềm năng', v: fMoney(r.d.value) },
                  { n: 'Mục tiêu tái tục', v: fMoney(r.d.target) },
                  { n: 'Phiếu đến lượt còn mở', v: fN(r.d.due_open) },
                ],
                foot: short > 0 ? `Thiếu ${fMoney(short)}` : 'Đủ mục tiêu',
                fc: short > 0 ? 'b' : 'g',
              },
            },
          ];
        })}
        lw={46} // allow-number: hình học (px) chép từ bản mẫu
        rw={112} // allow-number: hình học (px) chép từ bản mẫu
      />
    </ChartCard>,
  ];

  // Ba thẻ sau lấy số từ phần LOP (mig 918 xếp chỉ số 13–15 vào LOP), bản mẫu đặt ở Tái tục & quy mô.
  if (lop) {
    const l = lop.metrics;
    const roi = byBranch(l.M14_TI_LE_ROI.by_branch, branches);
    const roiHigh = pick(roi, (d) => d.dropout, 1);
    const active = byBranch(l.M13_DANG_HOC.by_branch, branches);
    const net = (d: { value: number; start: number }) => d.value - d.start;
    const netLow = pick(active, net, -1);
    const activeSeries = l.M13_DANG_HOC.series ?? [];
    const att = byBranch(l.M15_CHUYEN_CAN.by_branch, branches);
    const attLow = pick(att, (d) => d.value, -1);
    const weeks = l.M15_CHUYEN_CAN.series ?? [];
    const band: [number, number] | undefined =
      attendBad != null && attendGood != null
        ? [toRatio(attendBad), toRatio(attendGood)]
        : undefined;
    cards.push(
      <ChartCard
        key="roi"
        span="s4"
        sec="taituc"
        bad={statusOf(roiHigh?.d.status) === 'b'}
        eb={
          dropoutBad != null
            ? `Tỉ lệ dừng học giữa chừng · ngưỡng ${dropoutBad}%`
            : 'Tỉ lệ dừng học giữa chừng'
        }
        title={
          roiHigh && roiHigh.d.dropout != null
            ? `${roiHigh.branch.name} có ${fPct(roiHigh.d.dropout, 1)} học sinh dừng giữa chừng`
            : 'Chưa có học sinh đang học đầu kỳ'
        }
        foot="Không tính học sinh hết gói không tái tục"
      >
        <HBarsChart
          rows={roi.map((r) => ({
            cs: r.branch.slot,
            name: r.branch.code,
            v: ratio(r.d.dropout) ?? 0,
            lab: r.d.dropout == null ? '—' : fPct(r.d.dropout, 1),
            st: statusOf(r.d.status),
            tip: {
              title: r.branch.name,
              rows: [
                {
                  c: csColor(r.branch.slot),
                  n: 'Dừng giữa chừng',
                  v: r.d.dropout == null ? '—' : fPct(r.d.dropout, 1),
                },
                { n: 'Tỉ lệ rời lớp', v: r.d.value == null ? '—' : fPct(r.d.value, 1) },
                { n: 'Đang học đầu kỳ', v: fN(r.d.n ?? 0) },
              ],
            },
          }))}
          refs={
            dropoutBad != null ? [{ v: toRatio(dropoutBad), label: `Ngưỡng ${dropoutBad}%` }] : []
          }
          lw={52} // allow-number: hình học (px) chép từ bản mẫu
          min={0}
        />
      </ChartCard>,
      <ChartCard
        key="hsdh"
        span="s6"
        sec="taituc"
        bad={netLow != null && net(netLow.d) < 0}
        eb="Học sinh đang học cuối kỳ · tăng giảm ròng"
        title={
          netLow
            ? net(netLow.d) < 0
              ? `${netLow.branch.name} giảm ròng ${fN(-net(netLow.d))} học sinh trong kỳ`
              : 'Mọi cơ sở đều giữ hoặc tăng số học sinh đang học'
            : 'Chưa có học sinh đang học'
        }
      >
        <Panes
          panes={[
            {
              title: 'Cuối kỳ · ròng trong kỳ',
              body: (
                <HBarsChart
                  rows={active.map((r) => ({
                    cs: r.branch.slot,
                    name: r.branch.code,
                    v: r.d.value,
                    lab: `${fN(r.d.value)}  ${signed(net(r.d))}`,
                    st: net(r.d) >= 0 ? 'g' : 'b',
                    tip: {
                      title: r.branch.name,
                      rows: [
                        { c: csColor(r.branch.slot), n: 'Đầu kỳ', v: fN(r.d.start) },
                        { n: 'Vào lớp', v: `+${fN(r.d.in)}` },
                        { n: 'Rời lớp', v: `−${fN(r.d.out)}` },
                        { n: 'Cuối kỳ', v: fN(r.d.value) },
                      ],
                      foot: `Ròng ${signed(net(r.d))}`,
                      fc: net(r.d) >= 0 ? 'g' : 'b',
                    },
                  }))}
                  lw={52} // allow-number: hình học (px) chép từ bản mẫu
                  rw={72} // allow-number: hình học (px) chép từ bản mẫu
                  min={0}
                />
              ),
            },
            {
              title: '12 tháng · toàn hệ thống',
              body: (
                <LinesChart
                  labels={monthLabels(activeSeries)}
                  series={systemLine(activeSeries.map((p) => p.value))}
                  yFmt={fN}
                  vFmt={fN}
                  xEvery={3}
                  rw={70} // allow-number: hình học (px) chép từ bản mẫu
                  lw={36} // allow-number: hình học (px) chép từ bản mẫu
                />
              ),
            },
          ]}
        />
      </ChartCard>,
      <ChartCard
        key="cc"
        span="s6"
        sec="taituc"
        bad={statusOf(attLow?.d.status) === 'b'}
        eb={
          band
            ? `Chuyên cần trong kỳ · theo tuần · dải ${attendBad}–${attendGood}%`
            : 'Chuyên cần trong kỳ · theo tuần'
        }
        title={
          attLow && attLow.d.value != null
            ? `Chuyên cần ${attLow.branch.name} thấp nhất hệ thống, còn ${fPct(attLow.d.value, 1)}`
            : 'Chưa có buổi đã điểm danh trong kỳ'
        }
        foot="Chuyên cần giảm thì 1–2 tháng sau tái tục giảm"
      >
        <Panes
          panes={[
            {
              title: `${monthName} · ${n} cơ sở`,
              flex: 0.85, // allow-number: tỉ lệ khung chép từ bản mẫu
              body: (
                <HBarsChart
                  rows={att.map((r) => ({
                    cs: r.branch.slot,
                    name: r.branch.code,
                    v: ratio(r.d.value) ?? 0,
                    lab: r.d.value == null ? '—' : fPct(r.d.value, 1),
                    st: statusOf(r.d.status),
                    tip: {
                      title: r.branch.name,
                      rows: [
                        {
                          c: csColor(r.branch.slot),
                          n: 'Chuyên cần',
                          v: r.d.value == null ? '—' : fPct(r.d.value, 1),
                        },
                        { n: 'Lượt đã điểm danh', v: fN(r.d.n) },
                      ],
                    },
                  }))}
                  {...(band ? { band } : {})}
                  lw={52} // allow-number: hình học (px) chép từ bản mẫu
                  rw={48} // allow-number: hình học (px) chép từ bản mẫu
                  min={0}
                  max={1}
                />
              ),
            },
            {
              title: '12 tuần · toàn hệ thống',
              flex: 1.15, // allow-number: tỉ lệ khung chép từ bản mẫu
              body: (
                <LinesChart
                  labels={weeks.map((w) => weekLabel(w.week))}
                  series={systemLine(weeks.map((w) => ratio(w.value)))}
                  {...(band ? { band, bandLabel: `Dải an toàn ${attendBad}–${attendGood}%` } : {})}
                  yFmt={(v) => fP(v)}
                  vFmt={(v) => fP(v, 1)}
                  xEvery={2}
                  rw={90} // allow-number: hình học (px) chép từ bản mẫu
                  lw={36} // allow-number: hình học (px) chép từ bản mẫu
                  tipTitle={(i) => `Tuần ${weeks[i] ? weekLabel(weeks[i].week) : ''}`}
                />
              ),
            },
          ]}
        />
      </ChartCard>,
    );
  }
  return <>{cards}</>;
}
