// Biểu đồ của Hồ sơ học sinh (GV2-05): đường theo buổi (em và trung bình lớp) và radar tiêu chí. SVG tự vẽ bằng màu của hệ thiết kế.
// Không chỉ dùng màu: lớp là nét đứt, trạng thái có chữ trên chấm, mỗi biểu đồ có chú giải và bảng số «Xem số liệu».
import { useCallback, type ReactNode } from 'react';
import { segments, type ChartPoint, type ChartTone } from './studentChartData';
import type { CriterionAvg } from './studentDashboardData';
import { PHONE_TEXT } from './StudentStatCard';
import { pointText } from './studentStatText';

const STROKE: Record<ChartTone, string> = {
  info: 'stroke-info-solid',
  success: 'stroke-success-solid',
  warning: 'stroke-warning-solid',
  danger: 'stroke-danger-solid',
};
const FILL: Record<ChartTone, string> = {
  info: 'fill-info-solid',
  success: 'fill-success-solid',
  warning: 'fill-warning-solid',
  danger: 'fill-danger-solid',
};

// Kích thước vẽ (px).
const STEP = 44; // allow-number: bề ngang mỗi buổi, đủ chỗ rê chuột
const LEFT = 40; // allow-number: chỗ cho nhãn trục dọc
const TOP = 18; // allow-number: chỗ cho chữ trên chấm
const PLOT = 120; // allow-number: chiều cao vùng vẽ
const BOTTOM = 34; // allow-number: chỗ cho ký hiệu đáy và nhãn trục ngang

export function ChartBox({
  title,
  hint,
  legend,
  children,
}: {
  title: string;
  hint?: string;
  legend?: ReactNode;
  children: ReactNode;
}) {
  return (
    <section
      aria-label={title}
      className="flex min-w-0 flex-col gap-2 rounded-control border border-border bg-surface p-3"
    >
      <div className="flex flex-wrap items-baseline justify-between gap-2">
        <h2 className="text-h4">{title}</h2>
        {hint && <p className={`text-caption text-fg-muted ${PHONE_TEXT}`}>{hint}</p>}
      </div>
      {children}
      {legend && <p className={`text-caption text-fg-muted ${PHONE_TEXT}`}>{legend}</p>}
    </section>
  );
}

export function SessionChart({
  name,
  points,
  min,
  max,
  ticks,
  tone = 'info',
  longLabels = false,
}: {
  /** Tên đọc cho trình đọc màn hình và tiêu đề bảng số. */
  name: string;
  points: ChartPoint[];
  min: number;
  max: number;
  ticks: { value: number; label: string }[];
  tone?: ChartTone;
  longLabels?: boolean;
}) {
  const step = longLabels ? STEP * 2 : STEP;
  const width = points.length * step;
  const x = (i: number) => i * step + step / 2;
  // Mở ra thấy buổi mới nhất: cuộn sẵn về cuối. Chỉ cuộn lại khi bề rộng đổi, không giật khi giáo viên đang kéo xem buổi cũ.
  const showLatest = useCallback(
    (el: HTMLDivElement | null) => {
      if (el) el.scrollLeft = width;
    },
    [width],
  );
  const y = (v: number) => TOP + PLOT - ((v - min) / (max - min)) * PLOT;
  const line = (values: (number | null)[]) =>
    segments(values).map((run) => run.map((i) => `${x(i)},${y(values[i] ?? min)}`).join(' '));
  return (
    <div className="flex min-w-0 flex-col gap-1">
      {/* Trục dọc đứng yên; nhiều buổi thì kéo ngang phần vẽ trong khung, trang không tràn. */}
      <div className="flex min-w-0">
        <svg width={LEFT} height={TOP + PLOT + BOTTOM} className="shrink-0" aria-hidden="true">
          {ticks.map((t) => (
            <text
              key={t.value}
              x={LEFT - 6}
              y={y(t.value) + 4}
              textAnchor="end"
              className="fill-fg-muted text-[11px]"
            >
              {t.label}
            </text>
          ))}
        </svg>
        <div
          ref={showLatest}
          className="focus-ring min-w-0 overflow-x-auto"
          tabIndex={0}
          role="group"
          aria-label={`Biểu đồ ${name}`}
        >
          <svg width={width} height={TOP + PLOT + BOTTOM} role="img" aria-label={name}>
            {ticks.map((t) => (
              <line
                key={t.value}
                x1={0}
                x2={width}
                y1={y(t.value)}
                y2={y(t.value)}
                className="stroke-border"
              />
            ))}
            {line(points.map((p) => p.ref)).map((d) => (
              <polyline
                key={d}
                points={d}
                fill="none"
                strokeWidth={2}
                strokeDasharray="5 4"
                className="stroke-fg-muted"
              />
            ))}
            {line(points.map((p) => p.own)).map((d) => (
              <polyline key={d} points={d} fill="none" strokeWidth={2} className={STROKE[tone]} />
            ))}
            {points.map((p, i) => (
              <g key={p.key}>
                <title>{`${p.label}: em ${p.ownText} · lớp ${p.refText}`}</title>
                {/* Vùng rê chuột rộng bằng cả cột. */}
                <rect
                  x={x(i) - step / 2}
                  y={0}
                  width={step}
                  height={TOP + PLOT + BOTTOM}
                  fill="transparent"
                />
                {p.own !== null && (
                  <circle
                    cx={x(i)}
                    cy={y(p.own)}
                    r={5}
                    strokeWidth={2}
                    className={`${FILL[p.tone ?? tone]} stroke-surface`}
                  />
                )}
                {p.own !== null && p.mark && (
                  <text
                    x={x(i)}
                    y={y(p.own) - 9}
                    textAnchor="middle"
                    className="fill-fg text-[11px] font-semibold"
                  >
                    {p.mark}
                  </text>
                )}
                {p.foot && (
                  <text
                    x={x(i)}
                    y={TOP + PLOT + 13}
                    textAnchor="middle"
                    className="fill-fg-label text-[12px]"
                  >
                    {p.foot}
                  </text>
                )}
                <text
                  x={x(i)}
                  y={TOP + PLOT + BOTTOM - 6}
                  textAnchor="middle"
                  className="fill-fg-muted text-[11px]"
                >
                  {p.label}
                </text>
              </g>
            ))}
          </svg>
        </div>
      </div>
      <details className={`text-caption ${PHONE_TEXT}`}>
        <summary className="focus-ring tap cursor-pointer text-link max-md:min-h-11 max-md:content-center">
          Xem số liệu
        </summary>
        <table aria-label={`Số liệu ${name}`} className="w-full">
          <thead className="text-left text-fg-muted">
            <tr>
              <th className="py-1">Buổi</th>
              <th className="py-1">Em</th>
              <th className="py-1">Trung bình lớp</th>
            </tr>
          </thead>
          <tbody>
            {points.map((p) => (
              <tr key={p.key} className="border-t border-border">
                <td className="py-1">{p.label}</td>
                <td className="py-1">{p.ownText}</td>
                <td className="py-1">{p.refText}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </details>
    </div>
  );
}

const SIZE = 300; // allow-number: cạnh vùng vẽ radar (px)
const RADIUS = 105; // allow-number: bán kính mức cao nhất (px)
const SCALE_MAX = 5; // allow-number: thang 5 mức của nhận xét (R-GV-02)
const LEVELS = [1, 2, 3, 4, SCALE_MAX]; // allow-number: các vòng mức

/** Radar các tiêu chí: số thứ tự quanh vòng, tên và điểm ở bảng ngay dưới (chữ dài không chen quanh hình). */
export function CriteriaRadar({ criteria }: { criteria: CriterionAvg[] }) {
  const center = SIZE / 2;
  const xy = (i: number, v: number) => {
    const angle = (Math.PI * 2 * i) / criteria.length - Math.PI / 2;
    const r = (v / SCALE_MAX) * RADIUS;
    return [center + r * Math.cos(angle), center + r * Math.sin(angle)] as const;
  };
  const ring = (value: (c: CriterionAvg) => number | null) =>
    criteria.map((c, i) => xy(i, value(c) ?? 0).join(',')).join(' ');
  return (
    <div className="flex flex-col gap-2">
      <svg
        viewBox={`0 0 ${SIZE} ${SIZE}`}
        className="mx-auto w-full max-w-xs"
        role="img"
        aria-label="Điểm từng tiêu chí của em so với trung bình lớp"
      >
        {LEVELS.map((level) => (
          <polygon key={level} points={ring(() => level)} fill="none" className="stroke-border" />
        ))}
        {criteria.map((c, i) => {
          const [lx, ly] = xy(i, SCALE_MAX + 0.7); // allow-number: đặt số thứ tự ngoài vòng ngoài cùng
          return (
            <text
              key={`${c.name}-${i}`}
              x={lx}
              y={ly + 4}
              textAnchor="middle"
              className="fill-fg-label text-[12px]"
            >
              {i + 1}
            </text>
          );
        })}
        <polygon
          points={ring((c) => c.class_avg)}
          fill="none"
          strokeWidth={2}
          strokeDasharray="5 4"
          className="stroke-fg-muted"
        />
        <polygon
          points={ring((c) => c.own_avg)}
          strokeWidth={2}
          fillOpacity={0.12}
          className="fill-info-solid stroke-info-solid"
        />
      </svg>
      <table aria-label="Điểm từng tiêu chí" className={`w-full text-body ${PHONE_TEXT}`}>
        <thead className="text-left text-caption text-fg-muted">
          <tr>
            <th className="py-1">Tiêu chí</th>
            <th className="py-1 text-right">Em</th>
            <th className="py-1 text-right">Lớp</th>
          </tr>
        </thead>
        <tbody>
          {criteria.map((c, i) => (
            <tr key={`${c.name}-${i}`} className="border-t border-border">
              <td className="py-1">
                {i + 1}. {c.name}
              </td>
              <td className="tabular py-1 text-right">{pointText(c.own_avg)}</td>
              <td className="tabular py-1 text-right">{pointText(c.class_avg)}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}
