// Biểu đồ cột «Tỉ lệ tái tục 12 tháng và 2 tháng tới» (bản mẫu 24/12, drawRenew): tháng đã qua màu nhạt, tháng của kỳ màu nhấn,
// hai tháng tới gạch chéo viền đứt (chưa hết hạn: không chấm đạt hay chưa đạt), dải «Tái tục sớm» sau tháng của kỳ, vạch đứt ngưỡng.
import { Grads, Plot, Svg } from '../../charts/core';
import { barV, fN, fP, mix } from '../../charts/format';
import { delay, useSvgId, useTipProps } from '../../charts/hooks';
import { monthTag, pct01, type RenewPoint } from './renewPreview';

const AXIS_W = 40;
const TOP = 20;
const BOT = 44;
const TICKS = [0, 0.25, 0.5, 0.75, 1]; // allow-number: vạch trục 0–100% như bản mẫu
const BAR_MAX = 38; // allow-number: bề rộng cột tối đa như bản mẫu
const PAST_MIX = 60; // allow-number: phần trăm pha màu tháng đã qua, chép từ bản mẫu

export function RenewBarsChart({
  points,
  toYear,
  threshold,
}: {
  points: RenewPoint[];
  toYear: string;
  /** Ngưỡng xấu (0..1), null thì không vẽ vạch. */
  threshold: number | null;
}) {
  const tipProps = useTipProps();
  const id = useSvgId('rn');
  const lastPast = points.reduce((k, p, i) => (p.future ? k : i), -1);
  const nFuture = points.length - lastPast - 1;
  return (
    <Plot>
      {({ W, H }) => {
        const n = points.length || 1;
        const sl = (W - AXIS_W) / n;
        const cw = Math.min(BAR_MAX, sl * 0.58);
        const sy = (v: number) => TOP + (H - TOP - BOT) * (1 - v);
        return (
          <Svg W={W} H={H}>
            <Grads id={id} />
            {TICKS.map((t) => (
              <g key={t}>
                <line className="gl" x1={AXIS_W} x2={W} y1={sy(t)} y2={sy(t)} />
                <text x={AXIS_W - 8} y={sy(t) + 4} textAnchor="end">
                  {fP(t)}
                </text>
              </g>
            ))}
            {nFuture > 0 && (
              <>
                <rect
                  className="band"
                  x={AXIS_W + sl * (lastPast + 1)}
                  y={TOP - 12}
                  width={sl * nFuture}
                  height={H - TOP - BOT + 12}
                  rx="6"
                />
                <text
                  x={AXIS_W + sl * (lastPast + 1 + nFuture / 2)}
                  y={TOP + 4}
                  textAnchor="middle"
                  className="tl"
                >
                  Tái tục sớm
                </text>
              </>
            )}
            {threshold != null && (
              <line
                className="ref"
                x1={AXIS_W}
                x2={AXIS_W + sl * (lastPast + 1)}
                y1={sy(threshold)}
                y2={sy(threshold)}
              />
            )}
            {points.map((p, i) => {
              const v = pct01(p.value) ?? 0;
              const x = AXIS_W + sl * i + (sl - cw) / 2;
              const y = sy(v);
              const cur = i === lastPast;
              const fill = p.future
                ? `url(#${id}hatch)`
                : cur
                  ? 'var(--acc)'
                  : mix('var(--acc)', PAST_MIX);
              const tag = monthTag(p.month, toYear);
              return (
                <g
                  key={p.month}
                  {...tipProps({
                    title: `${tag}${p.future ? ' (chưa tới tháng)' : cur ? ' (kỳ đang xem)' : ''}`,
                    rows: [
                      { c: 'var(--acc)', n: p.future ? 'Đã chốt sớm' : 'Đã chốt', v: fN(p.chot) },
                      { n: 'Đến lượt', v: fN(p.due) },
                      { n: 'Tỉ lệ', v: p.value == null ? '—' : fP(v) },
                    ],
                    foot: p.future ? `Còn ${fN(p.due - p.chot)} em cần gọi trước` : '',
                  })}
                >
                  <rect className="hit" x={AXIS_W + sl * i} y={TOP} width={sl} height={H - TOP} />
                  <path
                    className="gy bar"
                    style={delay(i * 40, {
                      fill,
                      ...(p.future
                        ? { stroke: 'var(--acc)', strokeWidth: 1.5, strokeDasharray: '4 3' }
                        : {}),
                    })}
                    d={barV(x, y, cw, H - BOT - y, 4)}
                  />
                  <text x={x + cw / 2} y={y - 7} textAnchor="middle" className="tv">
                    {p.value == null ? '—' : fP(v)}
                  </text>
                  <text x={x + cw / 2} y={H - 24} textAnchor="middle" className="tl">
                    {tag}
                  </text>
                  <text x={x + cw / 2} y={H - 8} textAnchor="middle">
                    {fN(p.chot)}/{fN(p.due)}
                  </text>
                </g>
              );
            })}
          </Svg>
        );
      }}
    </Plot>
  );
}
