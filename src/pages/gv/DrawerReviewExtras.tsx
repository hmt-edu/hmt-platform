// Phần dưới ngăn kéo nhận xét một em (khung GV2-01_ngan_keo): radar «So với trung bình n buổi trước» (Thái độ, Kiến thức, Kỹ năng)
// và «BTVN buổi trước». Một lần gọi app.teacher_student_dashboard cho cả hai (dùng chung bộ nhớ đệm với màn Hồ sơ học sinh).
import { useQuery } from '@tanstack/react-query';
import { rpc, useDb } from '../../lib/db';
import { Spinner } from '../../ui/Feedback';
import { QueryErrorView } from '../../ui/QueryErrorView';
import {
  currentGroupAverages,
  previousGroupAverages,
  previousHomework,
  type GroupAverages,
} from './drawerTrend';
import {
  GROUP_LABEL,
  GROUP_ORDER,
  type ReviewCriterion,
  type ReviewDraft,
  type ReviewStudent,
} from './review';
import type { GroupCode, StudentDashboard } from './studentDashboardData';

const SIZE = 220; // allow-number: cạnh vùng vẽ radar (px)
const RADIUS = 70; // allow-number: bán kính mức cao nhất (px)
const SCALE_MAX = 5; // allow-number: thang 5 mức của nhận xét (R-V2-19)
const RINGS = [1, 2, 3, 4, SCALE_MAX]; // allow-number: các vòng mức
// Tên trục ngắn theo khung GV2-01_ngan_keo (bảng dưới hình dùng tên nhóm đầy đủ).
const AXIS_LABEL: Record<GroupCode, string> = {
  THAI_DO: 'Thái độ',
  TIEP_THU: 'Kiến thức',
  VAN_DUNG: 'Kỹ năng',
};

function pointText(v: number | null): string {
  return v === null ? '—' : v.toLocaleString('vi-VN', { maximumFractionDigits: 1 });
}

/** Radar ba nhóm tiêu chí: buổi này (nền màu) và trung bình các buổi trước (nét đứt). */
function GroupRadar({
  now,
  before,
  window,
}: {
  now: GroupAverages;
  before: GroupAverages;
  window: number;
}) {
  const groups = GROUP_ORDER as GroupCode[];
  const center = SIZE / 2;
  const xy = (i: number, v: number) => {
    const angle = (Math.PI * 2 * i) / groups.length - Math.PI / 2;
    const r = (v / SCALE_MAX) * RADIUS;
    return [center + r * Math.cos(angle), center + r * Math.sin(angle)] as const;
  };
  const ring = (value: (g: GroupCode) => number | null) =>
    groups.map((g, i) => xy(i, value(g) ?? 0).join(',')).join(' ');
  return (
    <svg
      viewBox={`0 0 ${SIZE} ${SIZE}`}
      className="mx-auto w-full max-w-[14rem]"
      role="img"
      aria-label={`Điểm từng nhóm buổi này so với trung bình ${window} buổi trước`}
    >
      {RINGS.map((level) => (
        <polygon key={level} points={ring(() => level)} fill="none" className="stroke-border" />
      ))}
      {groups.map((g, i) => {
        const [lx, ly] = xy(i, SCALE_MAX + 1.3); // allow-number: đặt tên nhóm ngoài vòng ngoài cùng
        return (
          <text key={g} x={lx} y={ly + 4} textAnchor="middle" className="fill-fg-label text-[12px]">
            {AXIS_LABEL[g]}
          </text>
        );
      })}
      <polygon
        points={ring((g) => before[g])}
        fill="none"
        strokeWidth={2}
        strokeDasharray="5 4"
        className="stroke-fg-muted"
      />
      <polygon
        points={ring((g) => now[g])}
        strokeWidth={2}
        fillOpacity={0.12}
        className="fill-info-solid stroke-info-solid"
      />
    </svg>
  );
}

export function DrawerReviewExtras({
  classId,
  sessionId,
  sessionDate,
  draft,
  student,
  criteria,
}: {
  classId: string;
  sessionId: string;
  sessionDate: string;
  draft: ReviewDraft;
  student: ReviewStudent;
  criteria: ReviewCriterion[];
}) {
  const supabase = useDb();
  // Cùng khoá với màn Hồ sơ học sinh khi không lọc ngày (toàn khoá).
  const dashboard = useQuery({
    queryKey: ['gv-student-dashboard', classId, student.student_id, null, null],
    queryFn: () =>
      rpc<StudentDashboard>(supabase, 'teacher_student_dashboard', {
        p_class_id: classId,
        p_student_id: student.student_id,
      }),
  });
  if (dashboard.isPending) return <Spinner label="Đang tải số liệu các buổi trước…" />;
  if (dashboard.isError)
    return (
      <QueryErrorView
        error={dashboard.error}
        subject="số liệu các buổi trước"
        onRetry={() => void dashboard.refetch()}
      />
    );
  const data = dashboard.data;
  const window = data.review_change.window;
  const now = currentGroupAverages(draft, student, criteria);
  const before = previousGroupAverages(data.sessions, sessionId, sessionDate, window);
  const homework = previousHomework(data.sessions, sessionId, sessionDate);
  const groups = GROUP_ORDER as GroupCode[];
  return (
    <>
      <section
        aria-label={`So với trung bình ${window} buổi trước`}
        className="flex flex-col gap-2"
      >
        <h3 className="text-body font-semibold">So với trung bình {window} buổi trước</h3>
        {before.used === 0 ? (
          <p className="text-caption text-fg-muted">Chưa có buổi trước có nhận xét để so sánh.</p>
        ) : (
          <>
            <GroupRadar now={now} before={before.averages} window={window} />
            <table aria-label="Điểm từng nhóm" className="w-full text-body">
              <thead className="text-left text-caption text-fg-muted">
                <tr>
                  <th className="py-1">Nhóm</th>
                  <th className="py-1 text-right">Buổi này</th>
                  <th className="py-1 text-right">TB {before.used} buổi trước</th>
                </tr>
              </thead>
              <tbody>
                {groups.map((g) => (
                  <tr key={g} className="border-t border-border">
                    <td className="py-1">{GROUP_LABEL[g] ?? g}</td>
                    <td className="tabular py-1 text-right">{pointText(now[g])}</td>
                    <td className="tabular py-1 text-right">{pointText(before.averages[g])}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </>
        )}
      </section>
      <section aria-label="BTVN buổi trước" className="flex flex-col gap-1">
        <h3 className="text-body font-semibold">BTVN buổi trước</h3>
        {homework?.status_code ? (
          <p className="text-body">
            {homework.status_name ?? homework.status_code}
            {homework.score !== null && (
              <span className="tabular"> · {pointText(homework.score)}</span>
            )}
          </p>
        ) : (
          <p className="text-caption text-fg-muted">Chưa có kết quả BTVN buổi trước.</p>
        )}
      </section>
    </>
  );
}
