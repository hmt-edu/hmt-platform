// GV11 Tổng quan: ba khối «Thái độ học tập», «Kiến thức», «Kỹ năng» (TB lớp, thang 5), thanh màu theo mức điểm + chú giải 4 mức (artifact).
// Dữ liệu hiện có: trung bình theo NHÓM từ app.teacher_class_review_trend. Thanh theo từng tiêu chí chờ hàm DB trả điểm trung bình lớp theo tiêu chí.
import { useQuery } from '@tanstack/react-query';
import { rpc, useDb } from '../../lib/db';
import { Spinner } from '../../ui/Feedback';
import type { IconName } from '../../ui/icons';
import { ClassOverviewBlock } from './ClassOverviewBlock';
import { pointText } from './classStudentsLogic';
import {
  REVIEW_SCORE_MAX,
  SCORE_BANDS,
  groupAverages,
  scoreBand,
  scoredRows,
  type ReviewGroup,
  type ReviewTrendRow,
} from './reviewChartLogic';

const CHART_SESSIONS = 7; // allow-number: số buổi gần nhất lấy trung bình

const BLOCKS: Record<ReviewGroup, { title: string; name: string; icon: IconName }> = {
  THAI_DO: { title: 'Thái độ học tập', name: 'Thái độ', icon: 'reports' },
  TIEP_THU: { title: 'Kiến thức', name: 'Kiến thức', icon: 'star' },
  VAN_DUNG: { title: 'Kỹ năng', name: 'Kỹ năng', icon: 'reports' },
};

export function ClassGroupBlock({ classId, group }: { classId: string; group: ReviewGroup }) {
  const supabase = useDb();
  const trend = useQuery({
    queryKey: ['gv-class-review-trend', classId],
    queryFn: () =>
      rpc<{ rows: ReviewTrendRow[] }>(supabase, 'teacher_class_review_trend', {
        p_class_id: classId,
        p_limit: CHART_SESSIONS,
      }),
  });
  const info = BLOCKS[group];
  const avg =
    groupAverages(scoredRows(trend.data?.rows ?? [])).find((a) => a.key === group)?.avg ?? null;
  const band = scoreBand(avg);
  return (
    <ClassOverviewBlock
      id={`gv11-${group}`}
      icon={info.icon}
      title={`${info.title} (TB lớp, thang ${REVIEW_SCORE_MAX})`}
    >
      {trend.isPending ? (
        <Spinner />
      ) : avg === null ? (
        <p className="text-body text-fg-muted">Chưa có buổi nào có điểm nhận xét.</p>
      ) : (
        <div className="grid grid-cols-[6rem_1fr_3rem] items-center gap-3">
          <span className="text-body">{info.name}</span>
          <span aria-hidden="true" className="h-2.5 overflow-hidden rounded-full bg-border">
            <span
              className="block h-full rounded-full"
              style={{
                width: `${(avg / REVIEW_SCORE_MAX) * 100}%`, // allow-number: đổi tỷ lệ sang phần trăm chiều rộng thanh
                background: band?.color,
              }}
            />
          </span>
          <span className="tabular text-right font-semibold">{pointText(avg)}</span>
        </div>
      )}
      <ul
        aria-label="Chú giải mức điểm"
        className="mt-auto flex flex-wrap gap-x-4 gap-y-1 text-caption text-fg-muted"
      >
        {SCORE_BANDS.map((b) => (
          <li key={b.band} className="flex items-center gap-1.5">
            <span
              aria-hidden="true"
              className="size-2 rounded-full"
              style={{ background: b.color }}
            />
            {b.label}
          </li>
        ))}
      </ul>
    </ClassOverviewBlock>
  );
}
