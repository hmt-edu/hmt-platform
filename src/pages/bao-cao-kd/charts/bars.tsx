// Biểu đồ thanh của Báo cáo Kinh doanh, chép hình học từ drawProgress, drawHBars, drawStack100, drawStackCols,
// drawStepRates, drawStaff của bản mẫu (design/hmt-canvas-baocao/Dashboard-HMT-ban-mau.html).
import type { CSSProperties } from 'react';
import { Grads, Plot, SDot, Svg } from './core';
import { delay, useSvgId, useTipProps, type Tip } from './hooks';
import { barH, barV, csColor, fN, fP, niceCount, sum, type Status } from './format';

// ---------------------------------------------------------------------------------------------------------------
// Tiến độ theo từng cơ sở: thanh so với mục tiêu (vạch 100%), vạch nhịp hôm nay, vạch trung bình hệ thống.

export type ProgressRow = {
  /** Ô màu cơ sở (1..8); không có thì dùng màu nhấn. */
  cs?: number;
  name: string;
  /** Tỉ lệ đạt so với mục tiêu (1 = đủ). */
  v: number;
  st: Status | null;
  /** Chữ giá trị (ví dụ «1,12 tỷ») và chữ phần trăm. */
  val: string;
  pct: string;
  tip: Tip;
};

export function ProgressChart({
  rows,
  pace,
  avg,
  avgLabel = 'TB hệ thống',
  max = 1.15,
  lw = 92,
  rw = 118, // allow-number: hình học (px) chép từ bản mẫu
}: {
  rows: ProgressRow[];
  pace?: number;
  avg?: number;
  avgLabel?: string;
  max?: number;
  lw?: number;
  rw?: number;
}) {
  const tipProps = useTipProps();
  const id = useSvgId('pr');
  return (
    <Plot>
      {({ W, H }) => {
        const n = rows.length || 1;
        const top = 26;
        const bot = avg != null ? 24 : 8;
        const x0 = lw;
        const x1 = W - rw;
        const mx = Math.max(max, ...rows.map((r) => r.v * 1.02));
        const sx = (v: number) => x0 + ((x1 - x0) * Math.min(v, mx)) / mx;
        const rh = (H - top - bot) / n;
        const bh = Math.min(12, rh * 0.4);
        return (
          <Svg W={W} H={H}>
            <Grads id={id} />
            {rows.map((r, i) => {
              const cy = top + rh * i + rh / 2;
              const fill = r.cs ? `url(#${id}pg${r.cs})` : `url(#${id}pga)`;
              return (
                <g key={r.name} data-cs={r.cs} {...tipProps(r.tip)}>
                  <rect
                    className="hit"
                    x="0"
                    y={cy - rh / 2 + 2}
                    width={W}
                    height={rh - 4}
                    rx="8"
                  />
                  {r.st && <SDot x={6} y={cy} s={r.st} />}
                  <text x="18" y={cy + 4} className="tl">
                    {r.name}
                  </text>
                  <rect
                    x={x0}
                    y={cy - bh / 2}
                    width={x1 - x0}
                    height={bh}
                    rx={bh / 2}
                    style={{ fill: 'var(--grid)' }}
                  />
                  <rect
                    className="gx bar"
                    style={delay(i * 40, { fill })}
                    x={x0}
                    y={cy - bh / 2}
                    width={Math.max(bh, sx(r.v) - x0)}
                    height={bh}
                    rx={bh / 2}
                  />
                  <text x={x1 + 14} y={cy + 4} className="tv">
                    {r.val}
                  </text>
                  <text x={W} y={cy + 4} textAnchor="end">
                    {r.pct}
                  </text>
                </g>
              );
            })}
            <line className="tgt" x1={sx(1)} x2={sx(1)} y1={top - 6} y2={H - bot + 2} />
            <text x={sx(1)} y={top - 12} textAnchor="middle" className="tl">
              Mục tiêu
            </text>
            {pace != null && pace < 1 && (
              <>
                <line className="ref" x1={sx(pace)} x2={sx(pace)} y1={top - 6} y2={H - bot + 2} />
                <text x={sx(pace) - 6} y={top - 12} textAnchor="end">
                  Nhịp hôm nay {fP(pace)}
                </text>
              </>
            )}
            {avg != null && (
              <>
                <line className="avg" x1={sx(avg)} x2={sx(avg)} y1={top} y2={H - bot + 4} />
                <text x={sx(avg)} y={H - 4} textAnchor="middle">
                  {avgLabel} {fP(avg)}
                </text>
              </>
            )}
          </Svg>
        );
      }}
    </Plot>
  );
}

// ---------------------------------------------------------------------------------------------------------------
// Thanh ngang, có vạch tham chiếu (trung bình, ngưỡng) và dải nền.

export type HBarRow = {
  name: string;
  v: number;
  /** Chữ sau đầu thanh. */
  lab: string;
  cs?: number;
  color?: string;
  st?: Status | null;
  tip?: Tip;
};
export type RefLine = {
  v: number;
  label: string;
  cls?: 'ref' | 'avg' | 'tgt';
  bottom?: boolean;
  anchor?: 'start' | 'middle' | 'end';
};

export function HBarsChart({
  rows,
  refs = [],
  band,
  min = 0,
  max,
  lw = 92,
  rw = 56,
  bh: bhMax = 20,
  noCs = false,
  rowH,
}: {
  rows: HBarRow[];
  refs?: RefLine[];
  band?: [number, number];
  min?: number;
  max?: number;
  lw?: number;
  rw?: number;
  bh?: number;
  /** Không gắn data-cs (biểu đồ không tham gia làm nổi theo cơ sở). */
  noCs?: boolean;
  /**
   * Chiều cao mỗi hàng (px). Có thì ô vẽ tự cao theo số thanh, không giãn theo thẻ: dùng cho thẻ cao tự động (`hauto`),
   * nơi `flex: 1` không có chỗ để giãn nên các thanh dồn vào vài chục px, nhãn đè nhau (Tester 10:16 28/12).
   */
  rowH?: number;
}) {
  const tipProps = useTipProps();
  const n = rows.length || 1;
  const top = refs.some((r) => !r.bottom) ? 24 : 4;
  const bot = refs.some((r) => r.bottom) ? 22 : 4;
  return (
    <Plot style={rowH == null ? undefined : { flex: 'none', height: n * rowH + top + bot }}>
      {({ W, H }) => {
        const mx = max ?? Math.max(...rows.map((r) => r.v), ...refs.map((r) => r.v)) * 1.08;
        const span = mx - min || 1;
        const x0 = lw;
        const x1 = W - rw;
        const sx = (v: number) => x0 + ((x1 - x0) * (v - min)) / span;
        const rh = (H - top - bot) / n;
        const bh = Math.min(bhMax, rh * 0.56);
        return (
          <Svg W={W} H={H}>
            {band && (
              <rect
                className="band"
                x={sx(band[0])}
                y={top - 4}
                width={sx(band[1]) - sx(band[0])}
                height={H - top - bot + 8}
              />
            )}
            <line className="ax" x1={x0} x2={x0} y1={top - 2} y2={H - bot + 2} />
            {/* Soi UX chat-soi (23/12): vạch tham chiếu vẽ TRƯỚC thanh và nhãn số, để vạch không cắt ngang chữ «16,1 tr». */}
            {refs.map((r) => {
              const x = sx(r.v);
              return (
                <g key={r.label}>
                  <line className={r.cls ?? 'ref'} x1={x} x2={x} y1={top - 4} y2={H - bot + 4} />
                  <text x={x} y={r.bottom ? H - 5 : top - 10} textAnchor={r.anchor ?? 'middle'}>
                    {r.label}
                  </text>
                </g>
              );
            })}
            {rows.map((r, i) => {
              const cy = top + rh * i + rh / 2;
              const c = r.color ?? (r.cs ? csColor(r.cs) : 'var(--acc)');
              return (
                <g
                  key={`${r.name}-${i}`}
                  data-cs={r.cs && !noCs ? r.cs : undefined}
                  {...(r.tip ? tipProps(r.tip) : {})}
                >
                  <rect
                    className="hit"
                    x="0"
                    y={cy - rh / 2 + 1}
                    width={W}
                    height={rh - 2}
                    rx="6"
                  />
                  {r.st && <SDot x={6} y={cy} s={r.st} />}
                  <text x={r.st ? 18 : 0} y={cy + 4} className="tl">
                    {r.name}
                  </text>
                  <path
                    className="gx bar"
                    style={delay(i * 40, { fill: c })}
                    d={barH(x0 + 1, cy - bh / 2, Math.max(0, sx(r.v) - x0 - 1), bh, 3)}
                  />
                  <text x={sx(r.v) + 8} y={cy + 4} className="tv">
                    {r.lab}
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

// ---------------------------------------------------------------------------------------------------------------
// Thanh chồng 100% (cơ cấu): mỗi hàng một cơ sở hoặc một nhóm.

export type StackDef = {
  name: string;
  /** Màu của phần theo ô cơ sở của hàng (0 = không theo cơ sở). */
  color: (cs: number) => string;
  /** Màu chữ phần trăm in trên phần. */
  tc: string;
};
export type Stack100Row = { name: string; parts: number[]; cs?: number; abs?: number[] };

/** Bề rộng tối thiểu của một phần để in chữ phần trăm lên nó. */
const STACK_LABEL_MIN = 36;
/** Chữ phần trăm trên thanh chồng hiện sau thanh (ms) và đậm vừa. */
const STACK_LABEL_MS = 600; // allow-number: hiệu ứng (ms) chép từ bản mẫu
const STACK_LABEL_WEIGHT = 600; // allow-number: độ đậm chữ chép từ bản mẫu
/** Bề rộng ước của một chữ trong chú giải (px), như bản mẫu. */
const LEGEND_CHAR_W = 6.6;

export function Stack100Chart({
  defs,
  rows,
  lw = 92,
}: {
  defs: StackDef[];
  rows: Stack100Row[];
  lw?: number;
}) {
  const tipProps = useTipProps();
  return (
    <Plot>
      {({ W, H }) => {
        const top = 30;
        const n = rows.length || 1;
        const rh = (H - top) / n;
        const bh = Math.min(26, rh * 0.6);
        let lx = 0;
        const legend = defs.map((d) => {
          const x = lx;
          lx += d.name.length * LEGEND_CHAR_W + 34;
          return (
            <g key={d.name}>
              <rect x={x} y="2" width="10" height="10" rx="3" style={{ fill: d.color(0) }} />
              <text x={x + 15} y="11" className="tl">
                {d.name}
              </text>
            </g>
          );
        });
        return (
          <Svg W={W} H={H}>
            {legend}
            {rows.map((r, i) => {
              const cy = top + rh * i + rh / 2;
              const tot = sum(r.parts) || 1;
              const bw = W - lw;
              let x = lw;
              return (
                <g key={r.name} data-cs={r.cs}>
                  <text x="0" y={cy + 4} className="tl">
                    {r.name}
                  </text>
                  {r.parts.map((p, k) => {
                    const w = (bw * p) / tot;
                    const last = k === r.parts.length - 1;
                    const ww = Math.max(0, w - (last ? 0 : 2));
                    const at = x;
                    x += w;
                    const d = defs[k];
                    if (ww <= 0 || !d) return null;
                    const col = d.color(r.cs ?? 0);
                    const absV = r.abs?.[k];
                    return (
                      <g key={d.name}>
                        <rect
                          className="gx bar"
                          style={delay(i * 50, { fill: col })}
                          x={at}
                          y={cy - bh / 2}
                          width={ww}
                          height={bh}
                          rx="3"
                          {...tipProps({
                            title: `${r.name} · ${d.name}`,
                            rows: [
                              { c: col, n: 'Tỉ trọng', v: fP(p / tot) },
                              ...(absV != null ? [{ n: 'Số lượng', v: fN(absV) }] : []),
                            ],
                          })}
                        />
                        {ww > STACK_LABEL_MIN && (
                          <text
                            x={at + 8}
                            y={cy + 4}
                            className="fd nohalo"
                            style={delay(STACK_LABEL_MS, {
                              fill: d.tc,
                              fontWeight: STACK_LABEL_WEIGHT,
                              pointerEvents: 'none',
                            })}
                          >
                            {fP(p / tot)}
                          </text>
                        )}
                      </g>
                    );
                  })}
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
// Cột chồng theo nhóm (ví dụ HS mới theo khối, mỗi khối chia theo nguồn).

export type StackColGroup = { name: string; parts: number[]; cs?: number; foot?: string };

export function StackColsChart({
  defs,
  groups,
  legend = true,
  legendCs = 0,
  lw = 34,
  cw: cwMax = 36,
  noCs = false,
  fmt = fN,
}: {
  defs: StackDef[];
  groups: StackColGroup[];
  legend?: boolean;
  legendCs?: number;
  lw?: number;
  cw?: number;
  noCs?: boolean;
  /** Định dạng nhãn tổng trên cột và số trong ô gợi ý; mặc định số nguyên (đếm học sinh, phiếu). */
  fmt?: (v: number) => string;
}) {
  const tipProps = useTipProps();
  return (
    <Plot>
      {({ W, H }) => {
        const top = legend ? 40 : 18;
        const bot = 24;
        const n = groups.length || 1;
        const slot = (W - lw) / n;
        const cw = Math.min(cwMax, slot * 0.5);
        const mx = niceCount(Math.max(1, ...groups.map((g) => sum(g.parts))), 3);
        const y1 = mx[mx.length - 1] ?? 1;
        const sy = (v: number) => ((H - top - bot) * v) / y1;
        let lx = 0;
        return (
          <Svg W={W} H={H}>
            {legend &&
              defs.map((d) => {
                const x = lx;
                lx += d.name.length * LEGEND_CHAR_W + 34;
                return (
                  <g key={d.name}>
                    <rect
                      x={x}
                      y="2"
                      width="10"
                      height="10"
                      rx="3"
                      style={{ fill: d.color(legendCs) }}
                    />
                    <text x={x + 15} y="11" className="tl">
                      {d.name}
                    </text>
                  </g>
                );
              })}
            {mx.map((t) => {
              const y = H - bot - sy(t);
              return (
                <g key={t}>
                  <line className="gl" x1={lw} x2={W} y1={y} y2={y} />
                  <text x={lw - 8} y={y + 4} textAnchor="end">
                    {fN(t)}
                  </text>
                </g>
              );
            })}
            {groups.map((g, i) => {
              const x = lw + slot * i + (slot - cw) / 2;
              let y = H - bot;
              const tot = sum(g.parts);
              return (
                <g
                  key={g.name}
                  data-cs={g.cs && !noCs ? g.cs : undefined}
                  {...tipProps({
                    title: g.name,
                    rows: defs.map((d, k) => ({
                      c: d.color(g.cs ?? 0),
                      n: d.name,
                      v: fmt(g.parts[k] ?? 0),
                    })),
                    foot: g.foot ?? '',
                  })}
                >
                  {g.parts.map((p, k) => {
                    const h = sy(p);
                    if (h <= 0) return null;
                    const last = k === g.parts.length - 1 || g.parts.slice(k + 1).every((v) => !v);
                    const hh = Math.max(0, h - (k ? 2 : 0));
                    const yTop = y - h;
                    y -= h;
                    return (
                      <path
                        key={k}
                        className="gy bar"
                        style={delay(i * 60, { fill: defs[k]?.color(g.cs ?? 0) })}
                        d={last ? barV(x, yTop, cw, hh, 3) : `M${x},${yTop}h${cw}v${hh}h${-cw}z`}
                      />
                    );
                  })}
                  <text x={x + cw / 2} y={H - bot - sy(tot) - 7} textAnchor="middle" className="tv">
                    {fmt(tot)}
                  </text>
                  <text x={x + cw / 2} y={H - 6} textAnchor="middle" className="tl">
                    {g.name}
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

// ---------------------------------------------------------------------------------------------------------------
// Tỉ lệ qua từng bước phễu của một cơ sở so với trung bình hệ thống.

export type StepRate = {
  from: string;
  to: string;
  rate: number;
  avg: number | null;
  st: Status | null;
  foot?: string;
};

export function StepRatesChart({
  steps,
  branchLabel = 'Cơ sở',
}: {
  steps: StepRate[];
  branchLabel?: string;
}) {
  const tipProps = useTipProps();
  return (
    <Plot>
      {({ W, H }) => {
        const n = steps.length || 1;
        const top = 6;
        const rh = (H - top) / n;
        const bh = 12;
        const sx = (v: number) => W * Math.max(0, Math.min(1, v));
        return (
          <Svg W={W} H={H}>
            {steps.map((r, i) => {
              const y = top + rh * i;
              const label = `${r.from} → ${r.to}`;
              return (
                <g
                  key={label}
                  {...tipProps({
                    title: label,
                    rows: [
                      { c: 'var(--acc)', n: branchLabel, v: fP(r.rate) },
                      ...(r.avg != null
                        ? [{ c: 'var(--cmp)', n: 'TB hệ thống', v: fP(r.avg) }]
                        : []),
                    ],
                    foot: r.foot ?? '',
                    fc: 'b',
                  })}
                >
                  <rect className="hit" x="0" y={y} width={W} height={rh - 4} rx="8" />
                  {r.st && <SDot x={5} y={y + 14} s={r.st} />}
                  <text x="16" y={y + 18} className="tl">
                    {label}
                  </text>
                  <text x={W} y={y + 18} textAnchor="end" className="tv" style={{ fontSize: 14 }}>
                    {fP(r.rate)}
                  </text>
                  <rect
                    x="0"
                    y={y + 30}
                    width={W}
                    height={bh}
                    rx="3"
                    style={{ fill: 'var(--grid)' }}
                  />
                  <path
                    className="gx bar"
                    style={delay(i * 50, { fill: 'var(--acc)' })}
                    d={barH(0, y + 30, sx(r.rate), bh, 3)}
                  />
                  {r.avg != null && (
                    <>
                      <line
                        x1={sx(r.avg)}
                        x2={sx(r.avg)}
                        y1={y + 25}
                        y2={y + 30 + bh + 5}
                        style={{ stroke: 'var(--text-2)', strokeWidth: 2 }}
                      />
                      <text x={sx(r.avg)} y={y + 30 + bh + 18} textAnchor="middle">
                        TB {fP(r.avg)}
                      </text>
                    </>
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
// Nhân viên × các mục tiêu: mỗi ô một thanh tiến độ so với mục tiêu, vạch nhịp hôm nay.

export type StaffCol = { label: string; fmt: (v: number) => string };
export type StaffRow = {
  name: string;
  cells: { v: number; target: number | null; st: Status | null }[];
};

/** Thang thanh của bảng nhân viên: tới 110% mục tiêu. */
const STAFF_HEADROOM = 1.1;

export function StaffChart({
  cols,
  rows,
  pace,
  style,
}: {
  cols: StaffCol[];
  rows: StaffRow[];
  pace: number;
  /** Cỡ ô vẽ (vd chiều cao theo số nhân viên). */
  style?: CSSProperties;
}) {
  const tipProps = useTipProps();
  const id = useSvgId('st');
  return (
    <Plot style={style}>
      {({ W, H }) => {
        const lw = 150; // allow-number: hình học (px) chép từ bản mẫu
        const cw = (W - lw) / (cols.length || 1);
        const top = 22;
        const rh = (H - top) / (rows.length || 1);
        return (
          <Svg W={W} H={H}>
            <Grads id={id} />
            {cols.map((c, j) => (
              <text key={c.label} x={lw + cw * j} y="12" className="tl">
                {c.label}
              </text>
            ))}
            {rows.map((p, i) => {
              const y = top + rh * i + rh / 2;
              return (
                <g key={`${p.name}-${i}`}>
                  <line className="gl" x1="0" x2={W} y1={top + rh * i} y2={top + rh * i} />
                  <text x="0" y={y + 4} className="tl">
                    {p.name}
                  </text>
                  {cols.map((c, j) => {
                    const cell = p.cells[j];
                    if (!cell) return null;
                    const x = lw + cw * j;
                    const bw = cw - 70;
                    const r = cell.target ? cell.v / cell.target : null;
                    return (
                      <g
                        key={c.label}
                        {...tipProps({
                          title: `${p.name} · ${c.label}`,
                          rows: [
                            { c: 'var(--acc)', n: 'Đạt', v: c.fmt(cell.v) },
                            {
                              n: 'Mục tiêu',
                              v: cell.target != null ? c.fmt(cell.target) : 'Chưa đặt',
                            },
                          ],
                          foot: r != null ? `${fP(r)} mục tiêu · nhịp ${fP(pace)}` : '',
                          fc: cell.st ?? '',
                        })}
                      >
                        <rect
                          x={x}
                          y={y - 12}
                          width={cw - 8}
                          height="24"
                          style={{ fill: 'transparent' }}
                        />
                        <rect
                          x={x}
                          y={y - 3}
                          width={bw}
                          height="6"
                          rx="3"
                          style={{ fill: 'var(--grid)' }}
                        />
                        {r != null && (
                          <rect
                            className="gx"
                            style={delay(i * 40, { fill: `url(#${id}pga)` })}
                            x={x}
                            y={y - 3}
                            width={Math.max(6, (bw * Math.min(STAFF_HEADROOM, r)) / STAFF_HEADROOM)}
                            height="6"
                            rx="3"
                          />
                        )}
                        {pace < 1 && (
                          <line
                            x1={x + (bw * pace) / STAFF_HEADROOM}
                            x2={x + (bw * pace) / STAFF_HEADROOM}
                            y1={y - 7}
                            y2={y + 7}
                            style={{
                              stroke: 'var(--text-3)',
                              strokeWidth: 1.5,
                              strokeDasharray: '2 2',
                            }}
                          />
                        )}
                        <text x={x + bw + 8} y={y + 4} className="tv">
                          {r != null ? fP(r) : '—'}
                        </text>
                        {cell.st && <SDot x={x + bw + 50} y={y} s={cell.st} r={3.5} />}
                      </g>
                    );
                  })}
                </g>
              );
            })}
          </Svg>
        );
      }}
    </Plot>
  );
}
