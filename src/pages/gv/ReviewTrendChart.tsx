// GV2-05 Biểu đồ đường «Điểm TB nhận xét cả lớp» (3 nhóm, theo buổi): nhãn ở cuối đường, rê vào điểm xem số, kèm bảng số cho trình đọc màn hình và người cần số.
import { REVIEW_GROUPS, scoreTicks, spreadLabels, type ReviewTrendRow } from './reviewChartLogic';
import { pointText } from './classStudentsLogic';
import { NARROW_TABLE, useMedia } from '../../ui/useMedia';

// Vẽ đúng tỉ lệ 1:1 (một đơn vị là một pixel): máy tính theo khung laptop 440×230, màn hẹp 340×220.
// SVG chỉ được co lại cho vừa khối chứa, không phóng to, nên chữ và chấm giữ nguyên cỡ trên màn rộng.
const WIDE = { width: 440, height: 230 }; // allow-number: kích thước khung vẽ SVG (px)
const NARROW = { width: 340, height: 220 }; // allow-number: kích thước khung vẽ SVG (px)
const LEFT = 30;
const LABEL_SPACE = 100; // allow-number: chỗ cho nhãn cuối đường (px)
const TOP = 12;
const X_AXIS_SPACE = 30; // allow-number: chỗ cho nhãn trục ngang (px)
const LABEL_GAP = 15;
const FONT = 12;

const sessionName = (r: ReviewTrendRow) => (r.session_no ? `B${r.session_no}` : 'Buổi');

export function ReviewTrendChart({ rows }: { rows: ReviewTrendRow[] }) {
  const size = useMedia(NARROW_TABLE) ? NARROW : WIDE;
  const plotRight = size.width - LABEL_SPACE;
  const bottom = size.height - X_AXIS_SPACE;
  const ticks = scoreTicks(rows);
  const low = ticks[0] ?? 0;
  const high = ticks[ticks.length - 1] ?? 1;
  const x = (i: number) =>
    rows.length === 1
      ? (LEFT + plotRight) / 2
      : LEFT + 8 + (i * (plotRight - LEFT - 16)) / (rows.length - 1);
  const y = (v: number) => bottom - ((v - low) / (high - low)) * (bottom - TOP);
  const series = REVIEW_GROUPS.map((g) => ({
    ...g,
    points: rows.flatMap((r, i) => {
      const value = r[g.key];
      return value === null ? [] : [{ x: x(i), y: y(value), value, row: r }];
    }),
  })).filter((s) => s.points.length > 0);
  const endLabels = spreadLabels(
    series.map((s) => {
      const end = s.points[s.points.length - 1]!;
      return { key: s.key, text: `${s.name} ${pointText(end.value)}`, y: end.y };
    }),
    LABEL_GAP,
  );
  return (
    <figure className="flex flex-col gap-2 rounded-control border border-border bg-surface p-3">
      <ul aria-label="Chú giải" className="flex flex-wrap gap-x-4 gap-y-1 text-caption">
        {series.map((s) => (
          <li key={s.key} className="flex items-center gap-1.5">
            <svg aria-hidden="true" width="24" height="8">
              <line
                x1="0"
                y1="4"
                x2="24"
                y2="4"
                stroke={s.color}
                strokeWidth="2"
                strokeDasharray={s.dash}
              />
            </svg>
            {s.name}
          </li>
        ))}
      </ul>
      <svg
        role="img"
        aria-label="Biểu đồ điểm trung bình nhận xét cả lớp theo buổi. Số cụ thể ở bảng bên dưới."
        viewBox={`0 0 ${size.width} ${size.height}`}
        style={{ maxWidth: size.width }}
        className="tabular h-auto w-full"
      >
        {ticks.map((t) => (
          <g key={t}>
            <line x1={LEFT} x2={plotRight} y1={y(t)} y2={y(t)} stroke="var(--border-default)" />
            <text
              x={LEFT - 6}
              y={y(t) + 4}
              textAnchor="end"
              fontSize={FONT}
              className="fill-fg-muted"
            >
              {pointText(t)}
            </text>
          </g>
        ))}
        {rows.map((r, i) => (
          <text
            key={r.session_id}
            x={x(i)}
            y={size.height - 8}
            textAnchor="middle"
            fontSize={FONT}
            className="fill-fg-muted"
          >
            {sessionName(r)}
          </text>
        ))}
        {series.map((s) => (
          <g key={s.key}>
            <polyline
              points={s.points.map((p) => `${p.x},${p.y}`).join(' ')}
              fill="none"
              stroke={s.color}
              strokeWidth="2"
              strokeDasharray={s.dash}
            />
            {s.points.map((p) => (
              <g key={p.row.session_id}>
                <circle
                  cx={p.x}
                  cy={p.y}
                  r="4"
                  fill="var(--bg-surface)"
                  stroke={s.color}
                  strokeWidth="2"
                />
                <circle cx={p.x} cy={p.y} r="12" fill="transparent">
                  <title>{`${sessionName(p.row)} · ${s.name} ${pointText(p.value)}`}</title>
                </circle>
              </g>
            ))}
          </g>
        ))}
        {endLabels.map((l) => (
          <text
            key={l.key}
            x={plotRight + 8}
            y={l.y + 4}
            fontSize={FONT}
            fontWeight="600"
            className="fill-fg"
          >
            {l.text}
          </text>
        ))}
      </svg>
      <details>
        <summary className="focus-ring tap flex min-h-11 cursor-pointer items-center text-caption font-medium">
          Xem bảng số
        </summary>
        <table className="tabular w-full text-caption">
          <caption className="sr-only">Điểm trung bình nhận xét cả lớp theo buổi</caption>
          <thead>
            <tr>
              <th scope="col" className="text-left">
                Buổi
              </th>
              {REVIEW_GROUPS.map((g) => (
                <th key={g.key} scope="col" className="text-right">
                  {g.name}
                </th>
              ))}
            </tr>
          </thead>
          <tbody>
            {rows.map((r) => (
              <tr key={r.session_id}>
                <th scope="row" className="text-left font-normal">
                  {sessionName(r)}
                </th>
                {REVIEW_GROUPS.map((g) => (
                  <td key={g.key} className="text-right">
                    {pointText(r[g.key])}
                  </td>
                ))}
              </tr>
            ))}
          </tbody>
        </table>
      </details>
    </figure>
  );
}
