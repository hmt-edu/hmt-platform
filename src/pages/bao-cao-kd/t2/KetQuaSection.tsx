// Phần «Kết quả» của Chi tiết cơ sở (14.3), dựng theo renderT2 của bản mẫu; số từ app.report_business (T2, KET_QUA, TUYEN_SINH).
import { HBarsChart, StaffChart, type StaffCol } from '../charts/bars';
import { fN, fMoney, fP, fTr, statusOf } from '../charts/format';
import { CumChart, SparkChart } from '../charts/lines';
import { ChartCard, DataChip, DeltaArrow, DeltaPill, KpiStrip, type Kpi } from '../charts/parts';
import { IcGrowth, IcMoney, IcRenew, IcStudent } from '../icons';
import { useReport } from '../reportContext';
import { cmpLabelOf } from '../tong-quan/data';
import { cumInput, cumValues, dimRows, ratio, staffRows, staffTitle } from './t2Logic';
import type { KetQua, Section } from './useT2Data';
import { EmptyNote } from '../ReportState';

/** Ba cột thẻ «Nhân viên × 3 mục tiêu» như bản mẫu; tiền đã đổi sang triệu trong staffRows. */
const STAFF_COLS: StaffCol[] = [
  { label: 'HS mới', fmt: fN },
  { label: 'DS mới', fmt: fTr },
  { label: 'DS tái tục', fmt: fTr },
];
/** Chiều cao bảng nhân viên: dòng tiêu đề cột và mỗi nhân viên một hàng (px, hình học bản mẫu). */
const STAFF_TOP = 22; // allow-number: hình học (px) chép từ bản mẫu
const STAFF_ROW = 44; // allow-number: hình học (px)
/** Mỗi thanh của thẻ «HS mới theo nguồn» cao 28px; thẻ cao theo số thanh (Tester 10:16 28/12). */
const SRC_ROW_H = 28; // allow-number: hình học (px)

export function KetQuaCards({ kq }: { kq: Section<KetQua> }) {
  const { period, cmp, month, goTo } = useReport();
  const m1 = kq.metrics.M01_DOANH_SO;
  const m2 = kq.metrics.M02_HS_MOI;
  const m3 = kq.metrics.M03_DS_TREN_HS_MOI;
  const m4 = kq.metrics.M04_CHIET_KHAU;
  // Nhịp và số ngày lấy theo CẢ THÁNG (period): tháng đang chạy thì kỳ gửi DB tới hôm nay nên meta.days_total chỉ là số ngày đã qua.
  const pace = period.pace;
  const staff = kq.metrics.STAFF_TARGETS;
  const soLab = cmpLabelOf(cmp, period.partial, month);
  const renew = m1.parts.renew + m1.parts.renew_out;
  const kpis: Kpi[] = [
    {
      label: 'Doanh số',
      icon: <IcMoney />,
      value: m1.value,
      target: m1.target ?? null,
      pace,
      status: statusOf(m1.status),
      fmt: fMoney,
      delta: <DeltaPill cur={m1.value} prev={m1.cmp} />,
      deltaLabel: soLab,
      hero: true,
    },
    {
      label: 'Doanh số mới',
      icon: <IcGrowth />,
      value: m1.parts.new,
      target: null,
      pace,
      status: null,
      fmt: fMoney,
      onClick: () => goTo('t2', { section: 'tuyensinh' }),
    },
    {
      label: 'Doanh số tái tục',
      icon: <IcRenew />,
      value: renew,
      target: null,
      pace,
      status: null,
      fmt: fMoney,
      onClick: () => goTo('t2', { section: 'taituc' }),
    },
    {
      label: 'Học sinh mới',
      icon: <IcStudent />,
      value: m2.value,
      target: m2.target ?? null,
      pace,
      status: statusOf(m2.status),
      fmt: fN,
      delta: <DeltaPill cur={m2.value} prev={m2.cmp} />,
      deltaLabel: soLab,
    },
  ];
  const daily = cumValues(m1.series.daily);
  const cum = cumInput(daily, m1.target ?? null, m1.forecast ?? m1.value);
  const months = m1.series.months12;
  const lag =
    period.partial && m1.target ? period.elapsed - (m1.value / m1.target) * period.days : 0;
  const src = dimRows(m2.by_dim?.source);
  const srcAll = src.reduce((a, r) => a + r.v, 0);
  const staffDisc = dimRows(m4.by_dim?.staff).filter((r) => r.v != null);
  const discHi = staffDisc.find((r) => r.st === 'b');
  const discAvg = ratio(m4.value);
  return (
    <>
      <KpiStrip items={kpis} />
      <div className="card s12 fx" style={{ height: 'auto' }}>
        <div className="fx-row">
          <div className="fx-t res">
            <span className="l">DS mới</span>
            <span className="v">{fMoney(m1.parts.new)}</span>
          </div>
          {/* Soi UX báo cáo Lô 2 (dòng 11): công thức phải ra đúng số. DS trên mỗi HS mới = DS mới ÷ HS mới nên vế phải bằng vế trái;
              Đã test, Chốt của phễu (cơ hội tạo trong kỳ) khác nguồn với HS mới, xem ở phần Tuyển sinh. */}
          <span className="fx-op">=</span>
          <div className="fx-t">
            <span className="l">HS mới</span>
            <span className="v">{m2.value == null ? '—' : fN(m2.value)}</span>
          </div>
          <span className="fx-op">×</span>
          <div className="fx-t">
            <span className="l">DS trên mỗi HS mới</span>
            <span className="v">
              {m3.value == null ? '—' : fMoney(m3.value)}
              {m3.value != null && <DeltaArrow cur={m3.value} prev={m3.cmp} />}
            </span>
          </div>
          <div className="fx-t fx-tot">
            <span className="l">Doanh số tháng</span>
            <span className="v" style={{ justifyContent: 'flex-end' }}>
              {fMoney(m1.value)}
              <DeltaArrow cur={m1.value} prev={m1.cmp} />
            </span>
          </div>
        </div>
        <div className="ch-f" style={{ marginTop: 0 }}>
          Mũi tên {soLab}, tô theo tốt / xấu · HS mới: học sinh của đơn Mới duyệt trong kỳ · phễu Đã
          test → Chốt (cơ hội tạo trong kỳ) ở phần Tuyển sinh · dòng doanh số tái tục có ở phần Tái
          tục &amp; quy mô
        </div>
      </div>
      <ChartCard
        span="s8"
        h="h360"
        sec="ketqua"
        bad={statusOf(m1.status) === 'b'}
        eb="Doanh số luỹ kế theo ngày"
        title={
          !m1.target
            ? 'Cơ sở chưa có mục tiêu doanh số tháng này'
            : period.partial
              ? lag > 0
                ? `Doanh số đang chậm ${lag.toFixed(1).replace('.', ',')} ngày so với nhịp mục tiêu`
                : 'Doanh số đang đi trước nhịp mục tiêu'
              : `Cả tháng đạt ${fP(m1.value / m1.target)} mục tiêu`
        }
      >
        <CumChart
          cum={cum.cum}
          target={cum.target}
          forecast={cum.forecast}
          daysInMonth={period.days}
          month={Number(month.slice(5, 7))}
          partial={period.partial}
        />
      </ChartCard>
      <div className="s4 stack fit">
        <ChartCard span="" h="hauto" sec="ketqua" eb="Doanh số trên mỗi HS mới">
          <div className="big">
            <span className="v">{m3.value == null ? '—' : fMoney(m3.value)}</span>
            {m3.value != null && <DeltaPill cur={m3.value} prev={m3.cmp} />}
          </div>
          <div className="ch-f">
            TB hệ thống {m3.system_avg == null ? '—' : fMoney(m3.system_avg)} · DS mới ÷ HS mới
          </div>
          <SparkChart
            values={months.map((x) => (x.hs_new ? x.new / x.hs_new : 0))}
            color="var(--acc)"
            fmt={fMoney}
            labels={months.map((x) => `${x.month.slice(5, 7)}/${x.month.slice(2, 4)}`)}
          />
        </ChartCard>
        <ChartCard span="" h="hauto" sec="ketqua" eb="HS mới theo nguồn">
          {src.length === 0 ? (
            <EmptyNote />
          ) : (
            <HBarsChart
              noCs
              lw={96}
              rowH={SRC_ROW_H}
              rows={src.map((r) => ({
                name: r.name,
                v: r.v,
                lab: fN(r.v),
                color: 'var(--acc)',
                tip: {
                  title: r.name,
                  rows: [
                    { c: 'var(--acc)', n: 'HS mới', v: fN(r.v) },
                    { n: 'Tỉ trọng', v: fP(srcAll ? r.v / srcAll : 0) },
                  ],
                },
              }))}
            />
          )}
        </ChartCard>
      </div>
      <ChartCard
        span="s6"
        sec="ketqua"
        bad={discHi != null}
        eb="% chiết khấu theo nhân viên"
        // Tester (Báo cáo KD CS2, 25/12): không có dữ liệu chiết khấu thì không kết luận «chiết khấu đều»; hiện trạng thái trống.
        title={
          staffDisc.length === 0
            ? undefined
            : discHi
              ? `${discHi.name} chiết khấu ${fP(ratio(discHi.v) ?? 0, 1)}, cao hơn TB cơ sở`
              : 'Chiết khấu đều, không ai vượt TB cơ sở quá ngưỡng'
        }
        foot="Ngưỡng vượt TB cơ sở đặt ở Cài đặt › Báo cáo"
      >
        {staffDisc.length === 0 ? (
          <EmptyNote />
        ) : (
          <HBarsChart
            noCs
            lw={110} // allow-number: bề rộng cột tên (px)
            rows={staffDisc.map((r) => ({
              name: r.name,
              v: ratio(r.v) ?? 0,
              lab: fP(ratio(r.v) ?? 0, 1),
              st: r.st,
              color: 'var(--acc)',
              tip: {
                title: r.name,
                rows: [
                  { c: 'var(--acc)', n: 'Chiết khấu', v: fP(ratio(r.v) ?? 0, 1) },
                  { n: 'Số dòng', v: fN(r.n ?? 0) },
                ],
              },
            }))}
            refs={
              discAvg == null
                ? []
                : [{ v: discAvg, label: `TB cơ sở ${fP(discAvg, 1)}`, cls: 'avg' }]
            }
          />
        )}
      </ChartCard>
      <ChartCard
        span="s6"
        h="hauto"
        sec="ketqua"
        eb="Nhân viên × 3 mục tiêu"
        title={staff ? staffTitle(staff) : undefined}
        tools={
          staff ? undefined : (
            <DataChip why="Chưa có mục tiêu và số đạt theo từng nhân viên (mục tiêu nhập ở Cấu hình › Mục tiêu tháng)." />
          )
        }
        foot="Mục tiêu nhân viên do trưởng cơ sở nhập theo tháng"
      >
        {staff && staff.length > 0 ? (
          <StaffChart
            cols={STAFF_COLS}
            rows={staffRows(staff)}
            pace={pace}
            style={{ height: STAFF_TOP + staff.length * STAFF_ROW }}
          />
        ) : (
          <EmptyNote />
        )}
      </ChartCard>
    </>
  );
}
