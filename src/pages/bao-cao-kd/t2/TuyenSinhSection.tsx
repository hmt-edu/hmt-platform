// Phần «Tuyển sinh» của Chi tiết cơ sở (14.3), dựng theo renderT2 và cohortCard của bản mẫu.
// Số từ app.report_business (T2, TUYEN_SINH, mig 917) và app.report_cohort (mig 919).
import { useState } from 'react';
import { HBarsChart, Stack100Chart, StepRatesChart } from '../charts/bars';
import { fN, fP, mix, statusOf } from '../charts/format';
import { HeatGrid } from '../charts/heat';
import { ChartCard, DataChip, Seg } from '../charts/parts';
import { FunnelChart } from '../charts/shapes';
import {
  cohortTitle,
  levelShort,
  FUNNEL_NOTE,
  TESTED_NOTE,
  heatRows,
  ratio,
  smallThreshold,
  STEP_LABEL,
  STEP_ORDER,
  worstStep,
} from './t2Logic';
import {
  useT2Cohort,
  type CohortGrain,
  type CohortTarget,
  type Section,
  type TuyenSinh,
} from './useT2Data';
import { EmptyNote, RetryButton } from '../ReportState';
import { EMPTY_TEXT, ERROR_TEXT } from '../stateText';

const GRAIN_OPTS = [
  ['NGAY', 'Ngày'],
  ['TUAN', 'Tuần'],
  ['THANG', 'Tháng'],
] as const;
const TARGET_OPTS = [
  ['CHOT', 'Chốt'],
  ['DA_TEST', 'Đã test'],
  ['HEN_TEST', 'Hẹn test'],
] as const;
const GRAIN_UNIT: Record<CohortGrain, string> = { NGAY: 'ngày', TUAN: 'tuần', THANG: 'tháng' };
const GRAIN_PREFIX: Record<CohortGrain, string> = { NGAY: 'N', TUAN: 'T', THANG: 'Th' };
const TARGET_LABEL: Record<CohortTarget, string> = {
  CHOT: 'chốt',
  DA_TEST: 'đã test',
  HEN_TEST: 'hẹn test',
};
/** Độ đậm màu nhấn của 5 mức học lực, như bản mẫu (ramp 100 → 18). */
const LEVEL_RAMP = [100, 78, 56, 36, 18]; // allow-number: độ đậm (%) chép từ bản mẫu

function CohortCard() {
  const [grain, setGrain] = useState<CohortGrain>('TUAN');
  const [target, setTarget] = useState<CohortTarget>('CHOT');
  const q = useT2Cohort(target, grain);
  const groups = q.data?.branches[0]?.cohorts ?? [];
  const unit = GRAIN_UNIT[grain];
  const small = smallThreshold(groups);
  return (
    <ChartCard
      span="s12"
      h="hauto"
      sec="tuyensinh"
      eb={`Cohort chuyển đổi · % ${TARGET_LABEL[target]} luỹ kế theo ${unit} kể từ lúc tạo cơ hội`}
      title={q.isError ? ERROR_TEXT : cohortTitle(groups, unit, TARGET_LABEL[target])}
      tools={
        <>
          <Seg label="Kiểu kỳ" options={GRAIN_OPTS} value={grain} onChange={setGrain} />
          <Seg label="Bước đích" options={TARGET_OPTS} value={target} onChange={setTarget} />
        </>
      }
      foot="n = cỡ nhóm; nhóm mờ là nhóm nhỏ hơn mẫu tối thiểu ở Cài đặt › Báo cáo · ô trống: chưa đủ kỳ"
    >
      {q.isError ? (
        <div className="ch-f">
          <RetryButton onRetry={() => void q.refetch()} />
        </div>
      ) : (
        <div style={{ marginTop: 14 }}>
          <HeatGrid
            rows={heatRows(groups, grain)}
            cols={q.data?.meta.cols ?? 0}
            colPrefix={GRAIN_PREFIX[grain]}
            daily={grain === 'NGAY'}
            smallBelow={small}
            valueLabel={`${TARGET_LABEL[target][0]?.toUpperCase() ?? ''}${TARGET_LABEL[target].slice(1)} luỹ kế`}
          />
        </div>
      )}
    </ChartCard>
  );
}

export function TuyenSinhCards({ ts }: { ts: Section<TuyenSinh> }) {
  const m5 = ts.metrics.M05_SO_DAT_BUOC;
  const m6 = ts.metrics.M06_TI_LE_QUA_BUOC;
  const m7 = ts.metrics.M07_HS_DA_TEST;
  const m8 = ts.metrics.M08_CO_HOI_MAT;
  const counts = STEP_ORDER.map((s) => m5.value.find((x) => x.step === s)?.count ?? 0);
  const rates = m6.value;
  const worst = worstStep(rates);
  const avgRates = STEP_ORDER.slice(1).map((s) =>
    ratio(rates.find((r) => r.step === s)?.system_avg),
  );
  const levels = m7.by_dim?.level ?? [];
  const levelAll = levels.reduce((a, r) => a + r.value, 0);
  const reasons = [...(m8.by_dim?.reason ?? [])].sort((a, b) => b.value - a.value);
  const lostAll = reasons.reduce((a, r) => a + r.value, 0);
  const top = reasons[0];
  return (
    <>
      <ChartCard
        span="s8"
        h="h360"
        sec="tuyensinh"
        bad={statusOf(worst?.status ?? null) === 'b'}
        eb="Số đạt từng bước · Khách mới → Chốt"
        title={
          worst && worst.value != null && worst.system_avg != null
            ? `Bước ${STEP_LABEL[STEP_ORDER[STEP_ORDER.indexOf(worst.step) - 1] ?? 'KHACH_MOI']} → ${STEP_LABEL[worst.step]} thấp nhất so TB hệ thống: ${fP(worst.value / 100)} so ${fP(worst.system_avg / 100)}` // allow-number: phần trăm sang tỉ lệ
            : 'Phễu của nhóm cơ hội tạo trong kỳ'
        }
        foot={`${FUNNEL_NOTE}${
          m5.imported_count > 0
            ? ` · có ${fN(m5.imported_count)} cơ hội nạp từ dữ liệu cũ trong nhóm`
            : ''
        }${
          // Q-117 (mig 936): số cơ hội ONLINE ở bước Khách mới, đã tính trong cơ sở này (cơ sở của nhân sự phụ trách).
          (m5.online_count ?? 0) > 0 ? ` · trong đó ONLINE: ${fN(m5.online_count ?? 0)}` : ''
        }`}
      >
        <FunnelChart
          max={Math.max(1, counts[0] ?? 0) * 1.08} // allow-number: chừa chỗ trên đỉnh phễu như bản mẫu
          steps={STEP_ORDER.map((s, i) => ({
            name: STEP_LABEL[s],
            short: STEP_LABEL[s],
            v: counts[i] ?? 0,
          }))}
          avgRates={avgRates}
        />
      </ChartCard>
      <ChartCard
        span="s4"
        h="h360"
        sec="tuyensinh"
        eb="Tỉ lệ qua từng bước"
        title={
          worst ? `Xem lại bước ${STEP_LABEL[worst.step].toLowerCase()}` : 'Tỉ lệ qua từng bước'
        }
        foot="Vạch xám: trung bình hệ thống"
      >
        <StepRatesChart
          steps={rates.map((r) => ({
            from: STEP_LABEL[STEP_ORDER[STEP_ORDER.indexOf(r.step) - 1] ?? 'KHACH_MOI'],
            to: STEP_LABEL[r.step],
            rate: ratio(r.value) ?? 0,
            avg: ratio(r.system_avg),
            st: statusOf(r.status),
            foot: `n = ${fN(r.n)}`,
          }))}
        />
      </ChartCard>
      <CohortCard />
      <ChartCard
        span="s6"
        sec="tuyensinh"
        eb="Phiếu test hoàn thành theo học lực"
        title={`${fN(m7.value)} học sinh hoàn thành phiếu test trong kỳ`}
        foot={TESTED_NOTE}
        tools={
          <DataChip why="Hàm báo cáo chỉ trả học lực của kỳ này; chưa có tháng trước và số hệ thống để so." />
        }
      >
        {levelAll === 0 ? (
          <EmptyNote />
        ) : (
          <Stack100Chart
            lw={96}
            rows={[{ name: 'Kỳ này', parts: levels.map((l) => l.value) }]}
            defs={levels.map((l, i) => ({
              name: levelShort(l.name),
              color: () =>
                mix('var(--acc)', LEVEL_RAMP[i] ?? LEVEL_RAMP[LEVEL_RAMP.length - 1] ?? 0),
              tc: i < 2 ? 'var(--on-strong)' : 'var(--text)', // allow-number: hai mức đậm nhất in chữ sáng
            }))}
          />
        )}
      </ChartCard>
      <ChartCard
        span="s6"
        sec="tuyensinh"
        eb="Cơ hội đã mất theo lý do"
        title={
          top && lostAll
            ? `Mất nhiều nhất vì «${(top.name ?? 'Chưa ghi').toLowerCase()}»: ${fP(top.value / lostAll)} số cơ hội mất`
            : EMPTY_TEXT
        }
      >
        <HBarsChart
          noCs
          lw={150} // allow-number: bề rộng cột tên (px)
          rows={reasons.map((r, k) => ({
            name: r.name ?? 'Chưa ghi',
            v: r.value,
            lab: `${fN(r.value)} · ${fP(lostAll ? r.value / lostAll : 0)}`,
            color: k === 0 ? 'var(--acc)' : 'color-mix(in srgb,var(--acc) 45%,transparent)',
            tip: {
              title: r.name ?? 'Chưa ghi',
              rows: [{ c: 'var(--acc)', n: 'Số cơ hội mất', v: fN(r.value) }],
            },
          }))}
        />
      </ChartCard>
    </>
  );
}
