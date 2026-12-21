// Biểu đồ đường của Báo cáo Kinh doanh, chép hình học từ drawLines, drawSpark, drawCum của bản mẫu
// (design/hmt-canvas-baocao/Dashboard-HMT-ban-mau.html). Thước dọc theo chuột vẽ bằng state React.
import { useState, type PointerEvent as ReactPointerEvent } from 'react';
import { Grads, Plot, Svg } from './core';
import { delay, useSvgId, useTip, useTipProps } from './hooks';
import { csColor, fP, fTr, fTrAx, nice, type Status } from './format';

/** Độ trễ hiệu ứng (ms) của từng lớp vẽ, như bản mẫu. */
const AREA_MS = 300; // allow-number: hiệu ứng (ms) chép từ bản mẫu
const END_DOT_MS = 800; // allow-number: hiệu ứng (ms) chép từ bản mẫu
const END_LABEL_MS = 850; // allow-number: hiệu ứng (ms) chép từ bản mẫu
const FC_MS = 900; // allow-number: hiệu ứng (ms) chép từ bản mẫu
const FC_DOT_MS = 1000; // allow-number: hiệu ứng (ms) chép từ bản mẫu
const FC_LABEL_MS = 1050; // allow-number: hiệu ứng (ms) chép từ bản mẫu
/** Lề phải của biểu đồ luỹ kế (chỗ nhãn mục tiêu, dự báo) và bề rộng nhãn số cuối đường. */
const CUM_RIGHT = 150; // allow-number: hình học (px) chép từ bản mẫu
const BADGE_W = 124; // allow-number: hình học (px) chép từ bản mẫu
const BADGE_GAP = 10;
/** Độ đậm chữ trên nhãn tối. */
const BADGE_WEIGHT = 650; // allow-number: độ đậm chữ chép từ bản mẫu

/** Khoảng cách tối thiểu giữa hai nhãn cuối đường (px), như bản mẫu. */
const END_LABEL_GAP = 15;
/** Bề rộng ước một chữ của nhãn cuối đường (px). */
const END_CHAR_W = 7;

export type Series = {
  name: string;
  /** Tên ngắn in ở cuối đường. */
  short?: string;
  values: (number | null)[];
  cs?: number;
  color?: string;
  /** Nét đứt màu so sánh (kỳ trước, trung bình). */
  dash?: boolean;
  /** Tô vùng dưới đường. */
  area?: boolean;
};

const colorOf = (se: Series) =>
  se.dash ? 'var(--cmp)' : (se.color ?? (se.cs ? csColor(se.cs) : 'var(--acc)'));

export function LinesChart({
  series,
  labels,
  yFmt,
  vFmt,
  yMin,
  yMax,
  ticks,
  band,
  bandLabel = '',
  refs = [],
  lw = 40,
  rw = 74,
  endLabels = true,
  xEvery,
  tipTitle,
  tipFoot,
  onHoverBranch,
}: {
  series: Series[];
  labels: string[];
  yFmt: (v: number) => string;
  vFmt: (v: number) => string;
  yMin?: number;
  yMax?: number;
  ticks?: number[];
  band?: [number, number];
  bandLabel?: string;
  refs?: { v: number; label: string }[];
  lw?: number;
  rw?: number;
  endLabels?: boolean;
  xEvery?: number;
  tipTitle?: (i: number) => string;
  tipFoot?: (i: number) => string;
  /** Rê chuột gần đường của một cơ sở (ô màu) thì báo để làm nổi trên cả trang Tầng 1. */
  onHoverBranch?: (cs: number | null) => void;
}) {
  const tip = useTip();
  const id = useSvgId('ln');
  const [hover, setHover] = useState<number | null>(null);
  return (
    <Plot>
      {({ W, H }) => {
        const L = lw;
        const R = endLabels ? rw : 8;
        const T = 10;
        const Bt = 22;
        const all = series.flatMap((s) => s.values.filter((v): v is number => v != null));
        let lo = yMin ?? Math.min(...all, ...(band ?? [Infinity]));
        let hi = yMax ?? Math.max(...all, ...(band ?? [-Infinity]));
        refs.forEach((r) => {
          lo = Math.min(lo, r.v);
          hi = Math.max(hi, r.v);
        });
        if (!Number.isFinite(lo)) lo = 0;
        if (!Number.isFinite(hi)) hi = 1;
        const tk = ticks ?? nice(hi, 4, yMin ?? lo - (hi - lo) * 0.15);
        const y0 = tk[0] ?? 0;
        const y1 = tk[tk.length - 1] ?? 1;
        const n = labels.length;
        const sx = (i: number) => L + (W - L - R) * (n === 1 ? 0.5 : i / (n - 1));
        const sy = (v: number) => T + (H - T - Bt) * (1 - (v - y0) / (y1 - y0 || 1));
        const every = xEvery ?? Math.ceil(n / 7);

        const paths = series.map((se) => {
          let d = '';
          let pen = false;
          let last = -1;
          se.values.forEach((v, i) => {
            if (v == null) {
              pen = false;
              return;
            }
            d += `${pen ? 'L' : 'M'}${sx(i).toFixed(1)},${sy(v).toFixed(1)}`;
            pen = true;
            last = i;
          });
          return { d, last, first: se.values.findIndex((v) => v != null) };
        });

        // Nhãn cuối đường: đẩy cho khỏi chồng nhau, giữ trong khung.
        const ends = series
          .map((se, k) => {
            const p = paths[k];
            const v = p && p.last >= 0 ? se.values[p.last] : null;
            return p && v != null && !se.dash ? { y: sy(v), x: sx(p.last), se, v } : null;
          })
          .filter((e): e is { y: number; x: number; se: Series; v: number } => e !== null)
          .sort((a, b) => a.y - b.y);
        for (let i = 1; i < ends.length; i++) {
          const prev = ends[i - 1];
          const cur = ends[i];
          if (prev && cur && cur.y - prev.y < END_LABEL_GAP) cur.y = prev.y + END_LABEL_GAP;
        }
        const lastEnd = ends[ends.length - 1];
        const ov = lastEnd ? lastEnd.y - (H - Bt) : 0;
        if (ov > 0) ends.forEach((e) => (e.y -= ov));

        const onMove = (e: ReactPointerEvent<SVGRectElement>) => {
          const svg = e.currentTarget.ownerSVGElement;
          if (!svg) return;
          const r = svg.getBoundingClientRect();
          const px = e.clientX - r.left;
          const py = e.clientY - r.top;
          const i = Math.max(
            0,
            Math.min(n - 1, Math.round((px - L) / ((W - L - R) / (n - 1 || 1)))),
          );
          setHover(i);
          let best: number | null = null;
          let bd = Infinity;
          series.forEach((se) => {
            const v = se.values[i];
            if (v == null || !se.cs || se.dash) return;
            const dd = Math.abs(sy(v) - py);
            if (dd < bd) {
              bd = dd;
              best = se.cs;
            }
          });
          const rows = series
            .filter((se) => se.values[i] != null)
            .map((se) => ({ c: colorOf(se), n: se.name, v: vFmt(se.values[i] ?? 0) }));
          tip.show(
            { title: tipTitle ? tipTitle(i) : labels[i], rows, foot: tipFoot ? tipFoot(i) : '' },
            e.clientX,
            e.clientY,
          );
          onHoverBranch?.(best);
        };
        const onLeave = () => {
          setHover(null);
          tip.hide();
          onHoverBranch?.(null);
        };

        return (
          <Svg W={W} H={H}>
            <Grads id={id} />
            {tk.map((t) => (
              <g key={t}>
                <line className="gl" x1={L} x2={W - R + 6} y1={sy(t)} y2={sy(t)} />
                <text x={L - 8} y={sy(t) + 4} textAnchor="end">
                  {yFmt(t)}
                </text>
              </g>
            ))}
            {band && (
              <>
                <rect
                  className="band"
                  x={L}
                  y={sy(band[1])}
                  width={W - R - L}
                  height={sy(band[0]) - sy(band[1])}
                />
                <text x={L + 6} y={sy(band[1]) + 14}>
                  {bandLabel}
                </text>
              </>
            )}
            {refs.map((r) => (
              <g key={r.label}>
                <line className="ref" x1={L} x2={W - R + 6} y1={sy(r.v)} y2={sy(r.v)} />
                <text x={L + 6} y={sy(r.v) - 6}>
                  {r.label}
                </text>
              </g>
            ))}
            {labels.map((l, i) =>
              (n - 1 - i) % every === 0 ? (
                <text key={`${l}-${i}`} x={sx(i)} y={H - 4} textAnchor="middle">
                  {l}
                </text>
              ) : null,
            )}
            {series.map((se, k) => {
              const p = paths[k];
              if (!p) return null;
              const c = colorOf(se);
              const lastV = p.last >= 0 ? se.values[p.last] : null;
              return (
                <g key={se.name} data-cs={se.cs}>
                  {se.area && p.last >= 0 && (
                    <>
                      <defs>
                        <linearGradient id={`${id}ag${k}`} x1="0" x2="0" y1="0" y2="1">
                          <stop offset="0" style={{ stopColor: c, stopOpacity: 0.28 }} />
                          <stop offset="1" style={{ stopColor: c, stopOpacity: 0 }} />
                        </linearGradient>
                      </defs>
                      <path
                        className="fd"
                        style={delay(AREA_MS, { fill: `url(#${id}ag${k})` })}
                        d={`${p.d}L${sx(p.last)},${sy(y0)}L${sx(p.first)},${sy(y0)}z`}
                      />
                    </>
                  )}
                  <path
                    className={se.dash ? '' : 'ln'}
                    pathLength={1}
                    style={delay(k * 60, {
                      fill: 'none',
                      stroke: c,
                      strokeWidth: se.dash ? 1.5 : 2,
                      strokeDasharray: se.dash ? '4 3' : undefined,
                      strokeLinejoin: 'round',
                      strokeLinecap: 'round',
                    })}
                    d={p.d}
                  />
                  {lastV != null && !se.dash && (
                    <circle
                      className="pop"
                      style={delay(END_DOT_MS + k * 60, {
                        fill: c,
                        stroke: 'var(--surface)',
                        strokeWidth: 2,
                      })}
                      cx={sx(p.last)}
                      cy={sy(lastV)}
                      r="4.5"
                    />
                  )}
                </g>
              );
            })}
            {endLabels &&
              ends.map((e) => {
                const name = e.se.short ?? e.se.name;
                return (
                  <g key={e.se.name} data-cs={e.se.cs} className="fd" style={delay(END_LABEL_MS)}>
                    <text x={e.x + 10} y={e.y + 4} className="tv">
                      {name}
                    </text>
                    <text x={e.x + 10 + name.length * END_CHAR_W + 6} y={e.y + 4}>
                      {vFmt(e.v)}
                    </text>
                  </g>
                );
              })}
            {hover != null && (
              <g className="xh">
                <line
                  x1={sx(hover)}
                  x2={sx(hover)}
                  y1={T}
                  y2={H - Bt}
                  style={{ stroke: 'var(--text-3)', strokeWidth: 1 }}
                />
                {series.map((se) => {
                  const v = se.values[hover];
                  return v == null ? null : (
                    <circle
                      key={se.name}
                      r="3.5"
                      cx={sx(hover)}
                      cy={sy(v)}
                      style={{ fill: colorOf(se), stroke: 'var(--surface)', strokeWidth: 2 }}
                    />
                  );
                })}
              </g>
            )}
            <rect
              className="xhov"
              x={L}
              y={T}
              width={Math.max(0, W - L - R)}
              height={Math.max(0, H - T - Bt)}
              style={{ fill: 'transparent' }}
              onPointerMove={onMove}
              onPointerLeave={onLeave}
            />
          </Svg>
        );
      }}
    </Plot>
  );
}

/** Đường nhỏ (sparkline) dưới số lớn. */
export function SparkChart({
  values,
  color,
  fmt,
  labels,
  className = 'plot',
  style,
}: {
  values: number[];
  color: string;
  fmt: (v: number) => string;
  labels: string[];
  className?: string | undefined;
  style?: React.CSSProperties | undefined;
}) {
  const tipProps = useTipProps();
  const id = useSvgId('sp');
  return (
    <Plot className={className} style={style}>
      {({ W, H }) => {
        const n = values.length;
        if (n === 0) return null;
        const mn = Math.min(...values);
        const mx = Math.max(...values);
        const pad = (mx - mn) * 0.15 || 1;
        const sx = (i: number) => 3 + ((W - 10) * i) / (n - 1 || 1);
        const sy = (v: number) => 4 + (H - 8) * (1 - (v - mn + pad) / (mx - mn + 2 * pad));
        const d = values
          .map((v, i) => `${i ? 'L' : 'M'}${sx(i).toFixed(1)},${sy(v).toFixed(1)}`)
          .join('');
        const lastV = values[n - 1] ?? 0;
        return (
          <Svg W={W} H={H}>
            <defs>
              <linearGradient id={id} x1="0" x2="0" y1="0" y2="1">
                <stop offset="0" style={{ stopColor: color, stopOpacity: 0.28 }} />
                <stop offset="1" style={{ stopColor: color, stopOpacity: 0 }} />
              </linearGradient>
            </defs>
            <path
              className="fd"
              style={{ fill: `url(#${id})` }}
              d={`${d}L${sx(n - 1)},${H}L${sx(0)},${H}z`}
            />
            <path
              className="ln"
              pathLength={1}
              style={{ fill: 'none', stroke: color, strokeWidth: 2, strokeLinejoin: 'round' }}
              d={d}
            />
            <circle
              className="pop"
              style={delay(END_DOT_MS, { fill: color, stroke: 'var(--surface)', strokeWidth: 2 })}
              cx={sx(n - 1)}
              cy={sy(lastV)}
              r="4"
            />
            {values.map((v, i) => (
              <rect
                key={i}
                x={sx(i) - W / n / 2}
                y="0"
                width={W / n}
                height={H}
                style={{ fill: 'transparent' }}
                {...tipProps({ title: labels[i], rows: [{ c: color, n: 'Giá trị', v: fmt(v) }] })}
              />
            ))}
          </Svg>
        );
      }}
    </Plot>
  );
}

/** Biên dự báo hai bên đường dự báo (±18% phần còn lại của tháng), như bản mẫu. */
const FORECAST_SPREAD = 0.18;

/**
 * Doanh số luỹ kế theo ngày trong tháng so với đường mục tiêu (từ 0 tới mục tiêu cuối tháng);
 * tháng đang chạy có thêm đoạn dự báo tới cuối tháng. Tiền tính bằng triệu.
 */
export function CumChart({
  cum,
  target,
  forecast,
  daysInMonth,
  month,
  partial,
}: {
  /** Luỹ kế đến hết từng ngày đã có số (ngày 1 là phần tử đầu). */
  cum: number[];
  target: number;
  forecast: number;
  daysInMonth: number;
  /** Tháng 1..12, để in nhãn ngày. */
  month: number;
  /** Tháng chưa hết: vẽ đoạn dự báo. */
  partial: boolean;
}) {
  const tip = useTip();
  const id = useSvgId('cu');
  const [hover, setHover] = useState<number | null>(null);
  const mm = String(month).padStart(2, '0');
  return (
    <Plot>
      {({ W, H }) => {
        const L = 48;
        const R = CUM_RIGHT;
        const T = 16;
        const Bt = 22;
        const dim = daysInMonth;
        const n = cum.length;
        const hi = Math.max(target, forecast * 1.06, ...cum, 1);
        const tk = nice(hi, 4);
        const y1 = tk[tk.length - 1] ?? 1;
        const sx = (d: number) => L + ((W - L - R) * d) / dim;
        const sy = (v: number) => T + (H - T - Bt) * (1 - v / y1);
        const pts: [number, number][] = [
          [0, 0],
          ...cum.map((v, i): [number, number] => [i + 1, v]),
        ];
        const d = pts
          .map((p, i) => `${i ? 'L' : 'M'}${sx(p[0]).toFixed(1)},${sy(p[1]).toFixed(1)}`)
          .join('');
        const last = cum[n - 1] ?? 0;
        const pct = (v: number) => (target ? fP(v / target) : '—');

        const onMove = (e: ReactPointerEvent<SVGRectElement>) => {
          const svg = e.currentTarget.ownerSVGElement;
          if (!svg) return;
          const r = svg.getBoundingClientRect();
          const dd = Math.max(
            1,
            Math.min(dim, Math.round((e.clientX - r.left - L) / ((W - L - R) / dim))),
          );
          setHover(dd);
          const tv = (target * dd) / dim;
          const act = dd <= n ? (cum[dd - 1] ?? null) : null;
          const fcAt = last + ((forecast - last) * (dd - n)) / (dim - n || 1);
          const st: Status | '' = act != null ? (act >= tv ? 'g' : 'b') : '';
          tip.show(
            {
              title: `Ngày ${String(dd).padStart(2, '0')}/${mm}`,
              rows: [
                act != null
                  ? { c: 'var(--acc)', n: 'Thực tế luỹ kế', v: fTr(act) }
                  : { c: 'var(--acc)', n: 'Dự báo', v: fTr(fcAt) },
                { c: 'var(--cmp)', n: 'Nhịp mục tiêu', v: fTr(tv) },
              ],
              foot:
                act != null
                  ? `${act >= tv ? '▲ Trước' : '▼ Sau'} nhịp ${fTr(Math.abs(act - tv))}`
                  : 'Chưa tới ngày này',
              fc: st,
            },
            e.clientX,
            e.clientY,
          );
        };

        const fy = Math.min(Math.max(sy(forecast), T + 30), H - Bt - 20);
        const ty = Math.abs(fy - sy(target)) < 36 ? (fy < sy(target) ? fy - 14 : fy + 14) : fy;
        return (
          <Svg W={W} H={H}>
            <Grads id={id} />
            {tk.map((t) => (
              <g key={t}>
                <line className="gl" x1={L} x2={W - R + 8} y1={sy(t)} y2={sy(t)} />
                <text x={L - 8} y={sy(t) + 4} textAnchor="end">
                  {fTrAx(t)}
                </text>
              </g>
            ))}
            {[1, 8, 15, 22, 29]
              .filter((dd) => dd <= dim)
              .map((dd) => (
                <text key={dd} x={sx(dd)} y={H - 4} textAnchor="middle">
                  {String(dd).padStart(2, '0')}/{mm}
                </text>
              ))}
            <line className="ref" x1={sx(0)} y1={sy(0)} x2={sx(dim)} y2={sy(target)} />
            <text x={sx(dim) + 8} y={sy(target) + 4} className="tl">
              Mục tiêu {fTr(target)}
            </text>
            <defs>
              <linearGradient id={`${id}g`} x1="0" x2="0" y1="0" y2="1">
                <stop offset="0" style={{ stopColor: 'var(--acc)', stopOpacity: 0.28 }} />
                <stop offset="1" style={{ stopColor: 'var(--acc)', stopOpacity: 0 }} />
              </linearGradient>
              <clipPath id={`${id}c`}>
                <rect className="gx" x={sx(0)} y="0" width={sx(n) - sx(0) + 2} height={H} />
              </clipPath>
            </defs>
            <path
              clipPath={`url(#${id}c)`}
              style={{ fill: `url(#${id}g)` }}
              d={`${d}L${sx(n)},${sy(0)}L${sx(0)},${sy(0)}z`}
            />
            {partial && n < dim && (
              <>
                <path
                  className="fd"
                  style={delay(FC_MS, { fill: `url(#${id}hatch)` })}
                  d={`M${sx(n)},${sy(last)}L${sx(dim)},${sy(last + (forecast - last) * (1 + FORECAST_SPREAD))}L${sx(dim)},${sy(last + (forecast - last) * (1 - FORECAST_SPREAD))}z`}
                />
                <line
                  className="fd"
                  style={delay(FC_MS, {
                    stroke: 'var(--acc)',
                    strokeWidth: 1.5,
                    strokeDasharray: '2 3',
                  })}
                  x1={sx(n)}
                  y1={sy(last)}
                  x2={sx(dim)}
                  y2={sy(forecast)}
                />
                <circle
                  className="pop"
                  style={delay(FC_DOT_MS, {
                    fill: 'var(--surface)',
                    stroke: 'var(--acc)',
                    strokeWidth: 2,
                  })}
                  cx={sx(dim)}
                  cy={sy(forecast)}
                  r="4"
                />
                <g className="fd" style={delay(FC_LABEL_MS)}>
                  <text x={sx(dim) + 8} y={ty - 4} className="tv" style={{ fontSize: 13 }}>
                    Dự báo {fTr(forecast)}
                  </text>
                  <text x={sx(dim) + 8} y={ty + 12}>
                    {pct(forecast)} mục tiêu
                  </text>
                </g>
              </>
            )}
            <path
              className="ln"
              pathLength={1}
              style={{
                fill: 'none',
                stroke: 'var(--acc)',
                strokeWidth: 2.25,
                strokeLinejoin: 'round',
              }}
              d={d}
            />
            <circle
              className="glow"
              style={{ fill: 'var(--acc)' }}
              cx={sx(n)}
              cy={sy(last)}
              r="5"
            />
            <circle
              className="pop"
              style={delay(END_LABEL_MS, {
                fill: 'var(--acc)',
                stroke: 'var(--surface)',
                strokeWidth: 2,
              })}
              cx={sx(n)}
              cy={sy(last)}
              r="5"
            />
            <g className="fd" style={delay(FC_MS)}>
              <rect
                x={sx(n) + (partial ? BADGE_GAP : -(BADGE_W + BADGE_GAP))}
                y={sy(last) + 12}
                width={BADGE_W}
                height="26"
                rx="13"
                style={{ fill: 'var(--tipbg)' }}
              />
              <text
                x={sx(n) + (partial ? BADGE_GAP + BADGE_W / 2 : -(BADGE_W / 2 + BADGE_GAP))}
                y={sy(last) + 29}
                textAnchor="middle"
                className="nohalo"
                style={{ fill: 'var(--tipfg)', fontWeight: BADGE_WEIGHT }}
              >
                {fTr(last)} · {pct(last)}
              </text>
            </g>
            {hover != null && (
              <g className="xh">
                <line
                  x1={sx(hover)}
                  x2={sx(hover)}
                  y1={T}
                  y2={H - Bt}
                  style={{ stroke: 'var(--text-3)' }}
                />
                {hover <= n && cum[hover - 1] != null && (
                  <circle
                    r="4"
                    cx={sx(hover)}
                    cy={sy(cum[hover - 1] ?? 0)}
                    style={{ fill: 'var(--acc)', stroke: 'var(--surface)', strokeWidth: 2 }}
                  />
                )}
                <circle
                  r="3"
                  cx={sx(hover)}
                  cy={sy((target * hover) / dim)}
                  style={{ fill: 'var(--cmp)', stroke: 'var(--surface)', strokeWidth: 2 }}
                />
              </g>
            )}
            <rect
              className="xhov"
              x={L}
              y={T}
              width={Math.max(0, W - L - R)}
              height={Math.max(0, H - T - Bt)}
              style={{ fill: 'transparent' }}
              onPointerMove={onMove}
              onPointerLeave={() => {
                setHover(null);
                tip.hide();
              }}
            />
          </Svg>
        );
      }}
    </Plot>
  );
}
