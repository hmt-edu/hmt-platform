// GV11 (canvas 13/12) khối «Điểm BTVN & kiểm tra (thang 10)» ở tab Tổng quan: đường BTVN TB và chấm kiểm tra theo buổi, một lời gọi
// app.teacher_class_score_series. Không tính điểm ở trình duyệt (chỉ đổi thang để vẽ); ô không có số thì không vẽ, không coi là 0.
import { useQuery } from '@tanstack/react-query';
import { errorOf, rpc, useDb } from '../../lib/db';
import { Alert, Spinner } from '../../ui/Feedback';
import { Button } from '../../ui/Button';
import { pointText } from './classStudentsLogic';
import {
  CHART_SCALE,
  scoredSessions,
  toChartScale,
  type ScoreSeries,
  type ScoreSeriesRow,
} from './scoreSeriesLogic';

const SESSIONS = 8; // allow-number: số buổi trên trục ngang, chỉ để hiển thị
const W = 440; // allow-number: khung vẽ SVG (px)
const H = 200; // allow-number: khung vẽ SVG (px)
const LEFT = 28;
const TOP = 10;
const BOTTOM = 26;
const TICKS = [0, 5, 10]; // allow-number: vạch trục điểm thang 10

const sessionName = (r: ScoreSeriesRow) => (r.session_no ? `B${r.session_no}` : 'Buổi');

export function ClassScoreChart({ classId }: { classId: string }) {
  const supabase = useDb();
  const q = useQuery({
    queryKey: ['gv-class-score-series', classId],
    queryFn: () =>
      rpc<ScoreSeries>(supabase, 'teacher_class_score_series', {
        p_class_id: classId,
        p_limit: SESSIONS,
      }),
  });
  const rows = scoredSessions(q.data?.rows ?? []);
  const hwMax = q.data?.scale.homework_max ?? null;
  const x = (i: number) =>
    rows.length === 1 ? (LEFT + W) / 2 : LEFT + 8 + (i * (W - LEFT - 24)) / (rows.length - 1);
  const y = (v: number) => H - BOTTOM - (v / CHART_SCALE) * (H - BOTTOM - TOP);
  const hw = rows.flatMap((r, i) => {
    const v = toChartScale(r.homework_avg, hwMax);
    return v === null ? [] : [{ r, x: x(i), y: y(v) }];
  });
  const tests = rows.flatMap((r, i) => {
    const v = toChartScale(r.test_avg, r.test_max);
    return v === null ? [] : [{ r, x: x(i), y: y(v) }];
  });
  return (
    <section aria-labelledby="gv11-btvn-kt" className="flex flex-col gap-2">
      <div className="flex flex-wrap items-baseline justify-between gap-2">
        <h2 id="gv11-btvn-kt" className="text-h4">
          Điểm BTVN &amp; kiểm tra
        </h2>
        <p className="text-caption text-fg-muted">Thang 10, theo buổi</p>
      </div>
      {q.isPending ? (
        <Spinner />
      ) : q.isError ? (
        <div className="flex flex-col gap-2">
          <Alert tone="danger">{errorOf(q.error).message}</Alert>
          <div>
            <Button onClick={() => void q.refetch()}>Thử lại</Button>
          </div>
        </div>
      ) : rows.length === 0 ? (
        <p className="text-body text-fg-muted">Chưa có buổi nào có điểm BTVN hoặc kiểm tra.</p>
      ) : (
        <figure className="flex flex-col gap-2 rounded-control border border-border bg-surface p-3">
          <ul aria-label="Chú giải" className="flex flex-wrap gap-x-4 gap-y-1 text-caption">
            <li className="flex items-center gap-1.5">
              <span aria-hidden="true" className="h-0.5 w-6 bg-info-solid" />
              BTVN TB
            </li>
            <li className="flex items-center gap-1.5">
              <span aria-hidden="true" className="size-2.5 bg-brand-500" />
              Kiểm tra
            </li>
          </ul>
          <svg
            role="img"
            aria-label="Biểu đồ điểm BTVN và kiểm tra của lớp theo buổi, thang 10. Số cụ thể ở bảng bên dưới."
            viewBox={`0 0 ${W} ${H}`}
            style={{ maxWidth: W }}
            className="tabular h-auto w-full"
          >
            {TICKS.map((t) => (
              <g key={t}>
                <line x1={LEFT} x2={W} y1={y(t)} y2={y(t)} stroke="var(--border-default)" />
                <text
                  x={LEFT - 6}
                  y={y(t) + 4}
                  textAnchor="end"
                  fontSize={12}
                  className="fill-fg-muted"
                >
                  {t}
                </text>
              </g>
            ))}
            {rows.map((r, i) => (
              <text
                key={r.session_id}
                x={x(i)}
                y={H - 8}
                textAnchor="middle"
                fontSize={12}
                className="fill-fg-muted"
              >
                {sessionName(r)}
              </text>
            ))}
            {hw.length > 1 && (
              <polyline
                points={hw.map((p) => `${p.x},${p.y}`).join(' ')}
                fill="none"
                stroke="var(--info-solid)"
                strokeWidth="2"
              />
            )}
            {hw.map((p) => (
              <circle
                key={p.r.session_id}
                cx={p.x}
                cy={p.y}
                r="4"
                fill="var(--bg-surface)"
                stroke="var(--info-solid)"
                strokeWidth="2"
              >
                <title>{`${sessionName(p.r)} · BTVN ${pointText(p.r.homework_avg)}`}</title>
              </circle>
            ))}
            {tests.map((p) => (
              <rect
                key={p.r.session_id}
                x={p.x - 5}
                y={p.y - 5}
                width="10"
                height="10"
                fill="var(--brand-500)"
              >
                <title>{`${sessionName(p.r)} · Kiểm tra ${pointText(p.r.test_avg)}/${p.r.test_max ?? ''}`}</title>
              </rect>
            ))}
          </svg>
          <details>
            <summary className="focus-ring tap flex min-h-11 cursor-pointer items-center text-caption font-medium">
              Xem bảng số
            </summary>
            <table className="w-full text-caption">
              <caption className="sr-only">Điểm BTVN và kiểm tra của lớp theo buổi</caption>
              <thead>
                <tr>
                  <th scope="col" className="text-left">
                    Buổi
                  </th>
                  <th scope="col" className="text-right">
                    BTVN TB (thang {hwMax ?? ''})
                  </th>
                  <th scope="col" className="text-right">
                    Kiểm tra
                  </th>
                </tr>
              </thead>
              <tbody>
                {rows.map((r) => (
                  <tr key={r.session_id}>
                    <th scope="row" className="text-left font-normal">
                      {sessionName(r)}
                    </th>
                    <td className="text-right">{pointText(r.homework_avg)}</td>
                    <td className="text-right">
                      {r.test_avg === null ? '—' : `${pointText(r.test_avg)}/${r.test_max ?? ''}`}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </details>
        </figure>
      )}
    </section>
  );
}
