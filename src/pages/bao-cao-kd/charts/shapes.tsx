// Biểu đồ phễu, chấm, thác nước, dải lớp, 12 tháng theo cơ sở của Báo cáo Kinh doanh; chép hình học từ
// drawFunnel, drawDots, drawWaterfall, drawStrip, drawSM12 của bản mẫu (design/hmt-canvas-baocao/).
import { Grads, Plot, Svg } from './core';
import { delay, useSvgId, useTipProps } from './hooks';
import { barV, csColor, fN, fP, fTr, fTrAx, h01, mix, nice } from './format';

// ---------------------------------------------------------------------------------------------------------------
// Phễu bậc thang: cột mỗi bước, dải nối, nhãn tỉ lệ qua bước (viền đỏ khi kém trung bình hệ thống).

export type FunnelStep = { name: string; short: string; v: number };

/** Độ trễ hiệu ứng (ms) của phễu, thác nước, 12 tháng, như bản mẫu. */
const LINK_MS = 300; // allow-number: hiệu ứng (ms) chép từ bản mẫu
const RATE_MS = 500; // allow-number: hiệu ứng (ms) chép từ bản mẫu
const STEP_MS = 80;
const WATER_STEP_MS = 120; // allow-number: hiệu ứng (ms) chép từ bản mẫu
const WATER_FIRST_MS = 150; // allow-number: hiệu ứng (ms) chép từ bản mẫu
const WATER_END_MS = 200; // allow-number: hiệu ứng (ms) chép từ bản mẫu
const WATER_LINK_MS = 100; // allow-number: hiệu ứng (ms) chép từ bản mẫu
const HATCH_MS = 700; // allow-number: hiệu ứng (ms) chép từ bản mẫu
const TARGET_MS = 500; // allow-number: hiệu ứng (ms) chép từ bản mẫu

/** Kém trung bình hệ thống từ chừng này (tỉ lệ) thì nhãn bước có viền đỏ, như bản mẫu (chỉ để tô, chấm trạng thái ở DB). */
const FUNNEL_BAD_GAP = 0.04;

export function FunnelChart({
  steps,
  max,
  cs,
  seriesName = '',
  avgRates,
  compact = false,
  className,
}: {
  steps: FunnelStep[];
  /** Trục chung khi nhiều phễu đặt cạnh nhau. */
  max: number;
  cs?: number;
  seriesName?: string;
  avgRates?: (number | null)[];
  compact?: boolean;
  className?: string | undefined;
}) {
  const tipProps = useTipProps();
  return (
    <Plot className={className}>
      {({ W, H }) => {
        const n = steps.length || 1;
        const top = compact ? 20 : 26;
        const bot = compact ? 20 : 40;
        const slot = W / n;
        const cw = Math.min(compact ? 30 : 64, slot * (compact ? 0.6 : 0.5));
        const sy = (v: number) => ((H - top - bot) * v) / (max || 1);
        const c = cs ? csColor(cs) : 'var(--acc)';
        const first = steps[0]?.v ?? 0;
        return (
          <Svg W={W} H={H}>
            {steps.map((st, i) => {
              const x = slot * i + (slot - cw) / 2;
              const h = sy(st.v);
              const y = H - bot - h;
              const shade = compact ? 40 + 15 * i : 32 + 17 * i;
              const next = steps[i + 1];
              let link = null;
              if (next) {
                const nx = slot * (i + 1) + (slot - cw) / 2;
                const nh = sy(next.v);
                const rate = st.v ? next.v / st.v : 0;
                const mxp = (x + cw + nx) / 2;
                const ry = H - bot - Math.max(nh, 0) / 2 - (compact ? 0 : 4);
                const avg = avgRates?.[i];
                const bad = avg != null && rate < avg - FUNNEL_BAD_GAP;
                link = (
                  <>
                    <path
                      className="fd"
                      style={delay(LINK_MS + i * STEP_MS, { fill: c, fillOpacity: 0.08 })}
                      d={`M${x + cw},${y}L${nx},${H - bot - nh}L${nx},${H - bot}L${x + cw},${H - bot}z`}
                    />
                    {!compact && (
                      <g
                        className="fd"
                        style={delay(RATE_MS + i * STEP_MS)}
                        {...tipProps({
                          title: `${st.name} → ${next.name}`,
                          rows: [
                            { c, n: seriesName || 'Cơ sở', v: fP(rate) },
                            ...(avg != null
                              ? [{ c: 'var(--cmp)', n: 'TB hệ thống', v: fP(avg) }]
                              : []),
                          ],
                          foot: bad ? 'Thấp hơn trung bình hệ thống' : '',
                          fc: 'b',
                        })}
                      >
                        <rect
                          x={mxp - 24}
                          y={ry - 11}
                          width="48"
                          height="22"
                          rx="11"
                          style={{
                            fill: 'var(--surface)',
                            stroke: bad ? 'var(--bad)' : 'var(--border)',
                            strokeWidth: bad ? 1.5 : 1,
                          }}
                        />
                        <text
                          x={mxp}
                          y={ry + 4}
                          textAnchor="middle"
                          className="tv"
                          style={bad ? { fill: 'var(--bad-t)' } : undefined}
                        >
                          {fP(rate)}
                        </text>
                      </g>
                    )}
                  </>
                );
              }
              return (
                <g key={st.name}>
                  {link}
                  <path
                    className="gy bar"
                    style={delay(i * 80, { fill: mix(c, shade) })}
                    d={barV(x, y, cw, h, 3)}
                    {...tipProps({
                      title: st.name,
                      rows: [{ c, n: seriesName, v: fN(st.v) }],
                      foot: i && first ? `${fP(st.v / first)} so với ${steps[0]?.name ?? ''}` : '',
                    })}
                  />
                  <text
                    x={x + cw / 2}
                    y={y - 7}
                    textAnchor="middle"
                    className="tv"
                    style={{ fontSize: compact ? 12 : 14 }}
                  >
                    {fN(st.v)}
                  </text>
                  <text
                    x={x + cw / 2}
                    y={H - bot + 16}
                    textAnchor="middle"
                    className={compact ? '' : 'tl'}
                  >
                    {compact ? st.short : st.name}
                  </text>
                </g>
              );
            })}
            <line className="ax" x1="0" x2={W} y1={H - bot} y2={H - bot} />
          </Svg>
        );
      }}
    </Plot>
  );
}

// ---------------------------------------------------------------------------------------------------------------
// Biểu đồ chấm: mỗi hàng một chỉ số, mỗi chấm một cơ sở, vạch trung bình hệ thống.

export type DotRow = {
  name: string;
  avg: number;
  vals: { cs: number; name: string; v: number; bad?: boolean }[];
  /** Ghi số đỏ trên chấm kém nhất. */
  flag?: { cs: number; v: number };
};

export function DotsChart({
  rows,
  ticks,
  lw = 132, // allow-number: hình học (px) chép từ bản mẫu
}: {
  rows: DotRow[];
  ticks: number[];
  lw?: number;
}) {
  const tipProps = useTipProps();
  return (
    <Plot>
      {({ W, H }) => {
        const R = 12;
        const top = 8;
        const bot = 22;
        const n = rows.length || 1;
        const t0 = ticks[0] ?? 0;
        const t1 = ticks[ticks.length - 1] ?? 1;
        const sx = (v: number) => lw + ((W - lw - R) * (v - t0)) / (t1 - t0 || 1);
        const rh = (H - top - bot) / n;
        return (
          <Svg W={W} H={H}>
            {ticks.map((t) => (
              <g key={t}>
                <line className="gl" x1={sx(t)} x2={sx(t)} y1={top} y2={H - bot} />
                <text x={sx(t)} y={H - 4} textAnchor="middle">
                  {fP(t)}
                </text>
              </g>
            ))}
            {rows.map((r, i) => {
              const cy = top + rh * i + rh / 2;
              const vs = r.vals.map((v) => v.v);
              return (
                <g key={r.name}>
                  <text x="0" y={cy + 4} className="tl">
                    {r.name}
                  </text>
                  {vs.length > 0 && (
                    <line
                      x1={sx(Math.min(...vs))}
                      x2={sx(Math.max(...vs))}
                      y1={cy}
                      y2={cy}
                      style={{ stroke: 'var(--grid)', strokeWidth: 6, strokeLinecap: 'round' }}
                    />
                  )}
                  <line
                    x1={sx(r.avg)}
                    x2={sx(r.avg)}
                    y1={cy - 11}
                    y2={cy + 11}
                    style={{ stroke: 'var(--cmp)', strokeWidth: 2 }}
                  />
                  {r.vals.map((v, k) => (
                    <g
                      key={v.cs}
                      data-cs={v.cs}
                      {...tipProps({
                        title: r.name,
                        rows: [
                          { c: csColor(v.cs), n: v.name, v: fP(v.v) },
                          { c: 'var(--cmp)', n: 'TB hệ thống', v: fP(r.avg) },
                        ],
                        foot: v.bad ? 'Thấp hơn TB hệ thống' : '',
                        fc: 'b',
                      })}
                    >
                      <circle cx={sx(v.v)} cy={cy} r="12" style={{ fill: 'transparent' }} />
                      <circle
                        className="pop"
                        style={delay(i * 60 + k * 40, {
                          fill: csColor(v.cs),
                          stroke: 'var(--surface)',
                          strokeWidth: 2,
                        })}
                        cx={sx(v.v)}
                        cy={cy}
                        r="6.5"
                      />
                    </g>
                  ))}
                  {r.flag && (
                    <text
                      x={sx(r.flag.v)}
                      y={cy - 12}
                      textAnchor="middle"
                      className="tv"
                      data-cs={r.flag.cs}
                      style={{ fill: 'var(--bad-t)' }}
                    >
                      {fP(r.flag.v)}
                    </text>
                  )}
                </g>
              );
            })}
          </Svg>
        );
      }}
    </Plot>
  );
}

// ---------------------------------------------------------------------------------------------------------------
// Thác nước: đầu kỳ → các bước vào (+) / ra (−) → cuối kỳ.

/** s: đầu kỳ, i: vào, o: ra, e: cuối kỳ. */
export type WaterStep = { name: string; v: number; t: 's' | 'i' | 'o' | 'e'; foot?: string };

/** Bước làm tròn đáy trục thác nước, như bản mẫu (đơn vị của số liệu, ví dụ học sinh). */
const WATER_BASE_STEP = 50;
/** Đáy trục thấp hơn cột thấp nhất chừng này phần của đầu kỳ. */
const WATER_BASE_PAD = 0.12;

export function WaterfallChart({
  steps,
  valueName = 'Học sinh',
}: {
  steps: WaterStep[];
  valueName?: string;
}) {
  const tipProps = useTipProps();
  return (
    <Plot>
      {({ W, H }) => {
        const top = 28;
        const bot = 44;
        const L = 36;
        const n = steps.length || 1;
        const slot = (W - L) / n;
        const cw = Math.min(46, slot * 0.56);
        let hi = 0;
        let run = 0;
        const pos = steps.map((st) => {
          let a: number;
          let b: number;
          if (st.t === 's' || st.t === 'e') {
            a = 0;
            b = st.v;
            run = st.v;
          } else if (st.t === 'i') {
            a = run;
            b = run + st.v;
            run = b;
          } else {
            a = run - st.v;
            b = run;
            run = a;
          }
          hi = Math.max(hi, b);
          return { a, b };
        });
        const mids = pos
          .filter((_, i) => steps[i]?.t !== 's' && steps[i]?.t !== 'e')
          .map((p) => p.a);
        const startV = steps[0]?.v ?? 0;
        const base = mids.length
          ? Math.max(
              0,
              Math.floor((Math.min(...mids) - startV * WATER_BASE_PAD) / WATER_BASE_STEP) *
                WATER_BASE_STEP,
            )
          : 0;
        const tk = nice(Math.max(hi, 1), 4, base);
        const y0 = tk[0] ?? 0;
        const y1 = tk[tk.length - 1] ?? 1;
        const sy = (v: number) => top + (H - top - bot) * (1 - (v - y0) / (y1 - y0 || 1));
        const c = 'var(--acc)';
        return (
          <Svg W={W} H={H}>
            {tk.map((t) => (
              <g key={t}>
                <line className="gl" x1={L} x2={W} y1={sy(t)} y2={sy(t)} />
                <text x={L - 8} y={sy(t) + 4} textAnchor="end">
                  {fN(t)}
                </text>
              </g>
            ))}
            {steps.map((st, i) => {
              const x = L + slot * i + (slot - cw) / 2;
              const p = pos[i] ?? { a: 0, b: 0 };
              const ya = sy(Math.max(p.a, y0));
              const yb = sy(p.b);
              const ends = st.t === 's' || st.t === 'e';
              const col = ends ? c : st.t === 'i' ? mix(c, 70) : mix(c, 32);
              const d =
                st.t === 's'
                  ? 0
                  : st.t === 'e'
                    ? WATER_STEP_MS * (n - 1) + WATER_END_MS
                    : WATER_STEP_MS * i + WATER_FIRST_MS;
              const sign = st.t === 'o' ? '−' : st.t === 'i' ? '+' : '';
              const words = st.name.split(' ');
              const half = Math.ceil(words.length / 2);
              const l1 = words.length > 2 ? words.slice(0, half).join(' ') : st.name;
              const l2 = words.length > 2 ? words.slice(half).join(' ') : '';
              const nextX = L + slot * (i + 1) + (slot - cw) / 2;
              const lv = st.t === 'o' ? p.a : p.b;
              return (
                <g key={`${st.name}-${i}`}>
                  <g
                    {...tipProps({
                      title: st.name,
                      rows: [
                        {
                          c: col,
                          n: st.t === 'o' ? 'Rời' : st.t === 'i' ? 'Vào' : valueName,
                          v: `${sign}${fN(st.v)}`,
                        },
                      ],
                      foot: st.foot ?? '',
                    })}
                  >
                    <path
                      className={`${st.t === 'o' ? 'dp' : 'gy'} bar`}
                      style={delay(d, { fill: col })}
                      d={
                        st.t === 'o'
                          ? `M${x},${yb}h${cw}v${ya - yb}h${-cw}z`
                          : barV(x, yb, cw, ya - yb, 3)
                      }
                    />
                    <text
                      className={`fd${ends ? ' tv' : ''}`}
                      style={delay(d + WATER_END_MS)}
                      x={x + cw / 2}
                      y={st.t === 'o' ? ya + 15 : yb - 7}
                      textAnchor="middle"
                    >
                      {sign}
                      {fN(st.v)}
                    </text>
                    <text x={x + cw / 2} y={H - bot + 17} textAnchor="middle" className="tl">
                      {l1}
                    </text>
                    {l2 && (
                      <text x={x + cw / 2} y={H - bot + 32} textAnchor="middle" className="tl">
                        {l2}
                      </text>
                    )}
                  </g>
                  {i < n - 1 && (
                    <line
                      className="fd"
                      style={delay(d + WATER_LINK_MS, {
                        stroke: 'var(--cmp)',
                        strokeWidth: 1,
                        strokeDasharray: '2 2',
                      })}
                      x1={x + cw}
                      x2={nextX}
                      y1={sy(lv)}
                      y2={sy(lv)}
                    />
                  )}
                </g>
              );
            })}
          </Svg>
        );
      }}
    </Plot>
  );
}

// ---------------------------------------------------------------------------------------------------------------
// Dải lấp đầy lớp: mỗi chấm một lớp theo tỉ lệ lấp đầy, hai vạch ngưỡng gộp lớp / mở thêm lớp.

export type StripClass = { name: string; fill: number; size: string; attendance: number | null };

/** Lớp đông tô đậm hẳn màu nhấn (pha 100% với đen của bản mẫu). */
const FULL_MIX = 100; // allow-number: phần trăm pha màu chép từ bản mẫu
/** Trục dải lớp tới 110% lấp đầy. */
const STRIP_MAX = 1.1;

export function StripChart({
  classes,
  low,
  high,
  counts,
}: {
  classes: StripClass[];
  /** Số lớp ghi trên ba vùng (vắng, vừa, đông) do máy chủ đếm; thiếu thì đếm theo chấm. Mig 960 (Q-130): máy chủ đếm theo nhóm lớp
   *  (Đại + Hình là một lớp) như thẻ «Lớp đang chạy», còn chấm vẫn là từng lớp. */
  counts?: [number, number, number] | undefined;
  /** Ngưỡng lớp vắng (cân nhắc gộp) và lớp đông (mở thêm), từ tham số. */
  low: number;
  high: number;
}) {
  const tipProps = useTipProps();
  return (
    <Plot>
      {({ W, H }) => {
        const L = 8;
        const R = 8;
        const top = 26;
        const bot = 22;
        const sx = (v: number) => L + ((W - L - R) * Math.min(v, STRIP_MAX)) / STRIP_MAX;
        const z = counts ?? [
          classes.filter((c) => c.fill < low).length,
          classes.filter((c) => c.fill >= low && c.fill <= high).length,
          classes.filter((c) => c.fill > high).length,
        ];
        const bandT = top + 28;
        const bandH = H - bot - bandT - 8;
        return (
          <Svg W={W} H={H}>
            {[0, 0.25, 0.5, 0.75, 1].map((t) => (
              <text key={t} x={sx(t)} y={H - 4} textAnchor="middle">
                {fP(t)}
              </text>
            ))}
            <line className="ax" x1={L} x2={W - R} y1={H - bot} y2={H - bot} />
            <rect
              className="band"
              x={sx(0)}
              y={top}
              width={sx(low) - sx(0)}
              height={H - top - bot}
              style={{ fill: 'var(--warn)', fillOpacity: 0.06 }}
            />
            <line className="ref" x1={sx(low)} x2={sx(low)} y1={top - 6} y2={H - bot} />
            <text x={sx(low) - 6} y={top - 10} textAnchor="end">
              Dưới {fP(low)}: cân nhắc gộp lớp
            </text>
            <line className="ref" x1={sx(high)} x2={sx(high)} y1={top - 6} y2={H - bot} />
            <text x={sx(high) + 6} y={top - 10} textAnchor="start">
              Trên {fP(high)}: mở thêm lớp
            </text>
            <text x={sx(low / 2)} y={top + 16} textAnchor="middle" className="tv">
              {z[0]} lớp
            </text>
            <text x={sx((low + high) / 2)} y={top + 16} textAnchor="middle" className="tv">
              {z[1]} lớp
            </text>
            <text x={sx((high + STRIP_MAX) / 2)} y={top + 16} textAnchor="middle" className="tv">
              {z[2]} lớp
            </text>
            {classes.map((c, i) => {
              const y = bandT + bandH * h01(`y${c.name}${i}`);
              const full = c.fill > high;
              const col =
                c.fill < low
                  ? 'var(--warn)'
                  : full
                    ? mix('var(--acc)', FULL_MIX, '#000')
                    : 'var(--acc)';
              return (
                <g
                  key={`${c.name}-${i}`}
                  {...tipProps({
                    title: c.name,
                    rows: [
                      { c: col, n: 'Lấp đầy', v: fP(c.fill) },
                      { n: 'Sĩ số', v: c.size },
                      ...(c.attendance != null ? [{ n: 'Chuyên cần', v: fP(c.attendance) }] : []),
                    ],
                    foot:
                      c.fill < low
                        ? 'Lớp vắng: cân nhắc gộp'
                        : full
                          ? 'Lớp đông: báo sale mở lớp'
                          : '',
                    fc: c.fill < low ? 'w' : '',
                  })}
                >
                  <circle cx={sx(c.fill)} cy={y} r="12" style={{ fill: 'transparent' }} />
                  <circle
                    className="pop"
                    style={delay((i % 20) * 25, {
                      fill: col,
                      fillOpacity: full ? 1 : 0.85,
                      stroke: full ? 'var(--text)' : 'var(--surface)',
                      strokeWidth: full ? 1.5 : 2,
                    })}
                    cx={sx(c.fill)}
                    cy={y}
                    r="6"
                  />
                </g>
              );
            })}
          </Svg>
        );
      }}
    </Plot>
  );
}

// ---------------------------------------------------------------------------------------------------------------
// 12 tháng, mỗi cơ sở một ô nhỏ: cột Mới + Tái tục, bậc mục tiêu, phần dự báo vân chéo. Tiền tính bằng triệu.

export type MonthBar = {
  label: string;
  moi: number;
  tt: number;
  target: number | null;
  forecast?: number | null;
};
export type MonthPanel = { cs: number; name: string; sub: string; months: MonthBar[] };

export function SmallMultiples12({
  panels,
  partialNote = '',
}: {
  panels: MonthPanel[];
  partialNote?: string;
}) {
  const tipProps = useTipProps();
  const id = useSvgId('sm');
  return (
    <Plot>
      {({ W, H }) => {
        const gap = 28;
        const k = panels.length || 1;
        const pw = (W - gap * (k - 1) - 38) / k;
        const top = 30;
        const bot = 20;
        const mxv = Math.max(
          1,
          ...panels.flatMap((p) =>
            p.months.map((m) => Math.max(m.moi + m.tt, m.forecast ?? 0, m.target ?? 0)),
          ),
        );
        const tk = nice(mxv, 3);
        const y1 = tk[tk.length - 1] ?? 1;
        const sy = (v: number) => ((H - top - bot) * v) / y1;
        return (
          <Svg W={W} H={H}>
            <Grads id={id} />
            {panels.map((p, pi) => {
              const ox = 38 + pi * (pw + gap);
              const n = p.months.length || 1;
              const slot = pw / n;
              const cw = Math.min(14, slot * 0.62);
              const c = csColor(p.cs);
              let tg = '';
              p.months.forEach((m, i) => {
                if (m.target == null) return;
                const ty = H - bot - sy(m.target);
                tg += `${tg ? 'L' : 'M'}${ox + slot * i + 2},${ty}L${ox + slot * (i + 1) - 2},${ty}`;
              });
              const mid = Math.floor((n - 1) / 2);
              return (
                <g key={p.cs} data-cs={p.cs}>
                  {tk.map((t) => {
                    const y = H - bot - sy(t);
                    return (
                      <g key={t}>
                        <line className="gl" x1={ox} x2={ox + pw} y1={y} y2={y} />
                        {pi === 0 && (
                          <text x={ox - 8} y={y + 4} textAnchor="end">
                            {fTrAx(t)}
                          </text>
                        )}
                      </g>
                    );
                  })}
                  <text x={ox} y="12" className="tv" style={{ fontSize: 13 }}>
                    {p.name}
                  </text>
                  <text x={ox + pw} y="12" textAnchor="end">
                    {p.sub}
                  </text>
                  {p.months.map((m, i) => {
                    const x = ox + slot * i + (slot - cw) / 2;
                    const hm = sy(m.moi);
                    const ht = sy(m.tt);
                    const yb = H - bot;
                    const fc = m.forecast ?? null;
                    return (
                      <g key={`${m.label}-${i}`}>
                        {fc != null && (
                          <rect
                            className="fd"
                            style={delay(HATCH_MS, { fill: `url(#${id}hatch${p.cs})` })}
                            x={x}
                            y={yb - sy(fc)}
                            width={cw}
                            height={Math.max(0, sy(fc) - hm - ht)}
                            rx="2"
                          />
                        )}
                        <g
                          {...tipProps({
                            title: `${p.name} · ${m.label}${fc != null ? partialNote : ''}`,
                            rows: [
                              { c, n: 'Mới', v: fTr(m.moi) },
                              { c: mix(c, 45), n: 'Tái tục', v: fTr(m.tt) },
                              ...(m.target != null
                                ? [{ c: 'var(--text-2)', n: 'Mục tiêu', v: fTr(m.target) }]
                                : []),
                              ...(fc != null ? [{ n: 'Dự báo cả tháng', v: fTr(fc) }] : []),
                            ],
                            foot: m.target ? `${fP((m.moi + m.tt) / m.target)} mục tiêu` : '',
                          })}
                        >
                          <rect
                            x={x - 2}
                            y={top}
                            width={cw + 4}
                            height={H - top - bot}
                            style={{ fill: 'transparent' }}
                          />
                          <path
                            className="gy bar"
                            style={delay(i * 30, { fill: c })}
                            d={`M${x},${yb - hm}h${cw}v${hm}h${-cw}z`}
                          />
                          <path
                            className="gy bar"
                            style={delay(i * 30 + 60, { fill: mix(c, 45) })}
                            d={barV(x, yb - hm - ht, cw, Math.max(0, ht - 2), 3)}
                          />
                        </g>
                        {(i === 0 || i === n - 1 || i === mid) && (
                          <text x={x + cw / 2} y={H - 4} textAnchor="middle">
                            {m.label}
                          </text>
                        )}
                      </g>
                    );
                  })}
                  {tg && (
                    <path
                      className="tgt fd"
                      style={delay(TARGET_MS, { strokeWidth: 1.5 })}
                      d={tg}
                    />
                  )}
                </g>
              );
            })}
          </Svg>
        );
      }}
    </Plot>
  );
}
