// GV11 Tổng quan: «Điểm nhận xét theo nhóm», ba thanh Thái độ, Kiến thức, Kỹ năng (canvas GV11, bản không cần hàm DB mới: trung bình
// theo NHÓM từ app.teacher_class_review_trend; thanh theo từng tiêu chí và biểu đồ BTVN, kiểm tra chờ hàm DB, Chat 13/12).
import { useQuery } from '@tanstack/react-query';
import { rpc, useDb } from '../../lib/db';
import { Spinner } from '../../ui/Feedback';
import { pointText } from './classStudentsLogic';
import {
  REVIEW_GROUPS,
  REVIEW_SCORE_MAX,
  groupAverages,
  scoredRows,
  type ReviewTrendRow,
} from './reviewChartLogic';

/** Cùng khoá truy vấn với «Điểm TB nhận xét cả lớp»: hai khối dùng chung một lần gọi. */
const CHART_SESSIONS = 7; // allow-number: số buổi gần nhất, giống biểu đồ đường bên cạnh

export function ClassGroupBars({ classId }: { classId: string }) {
  const supabase = useDb();
  const trend = useQuery({
    queryKey: ['gv-class-review-trend', classId],
    queryFn: () =>
      rpc<{ rows: ReviewTrendRow[] }>(supabase, 'teacher_class_review_trend', {
        p_class_id: classId,
        p_limit: CHART_SESSIONS,
      }),
  });
  const avgs = groupAverages(scoredRows(trend.data?.rows ?? []));
  const hasScores = avgs.some((a) => a.avg !== null);
  return (
    <section aria-labelledby="gv11-nx-nhom" className="flex flex-col gap-3">
      <div className="flex flex-wrap items-baseline justify-between gap-2">
        <h2 id="gv11-nx-nhom" className="text-h4">
          Điểm nhận xét theo nhóm
        </h2>
        <p className="text-caption text-fg-muted">TB {CHART_SESSIONS} buổi gần nhất</p>
      </div>
      {trend.isPending ? (
        <Spinner />
      ) : !hasScores ? (
        <p className="text-body text-fg-muted">Chưa có buổi nào có điểm nhận xét.</p>
      ) : (
        <ul className="flex flex-col gap-3 rounded-control border border-border bg-surface p-3">
          {REVIEW_GROUPS.map((g) => {
            const avg = avgs.find((a) => a.key === g.key)?.avg ?? null;
            return (
              <li key={g.key} className="grid grid-cols-[6rem_1fr_3rem] items-center gap-3">
                <span className="text-body">{g.name}</span>
                <span aria-hidden="true" className="h-2.5 overflow-hidden rounded-full bg-border">
                  <span
                    className="block h-full rounded-full"
                    style={{
                      width: `${avg === null ? 0 : (avg / REVIEW_SCORE_MAX) * 100}%`, // allow-number: đổi tỷ lệ sang phần trăm chiều rộng thanh
                      background: g.color,
                    }}
                  />
                </span>
                <span className="tabular text-right font-semibold">{pointText(avg)}</span>
              </li>
            );
          })}
        </ul>
      )}
    </section>
  );
}
