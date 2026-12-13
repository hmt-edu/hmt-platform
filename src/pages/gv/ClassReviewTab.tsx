// GV2-05 Chi tiết lớp, tab Nhận xét (ảnh điện thoại GV2-05_dt_tab_nhan_xet): biểu đồ điểm nhận xét cả lớp theo buổi và mỗi em một dòng (điểm, xu hướng, cảnh báo giảm điểm).
// Máy chủ quyết quyền xem và tính mọi số (app.teacher_class_review_trend, app.teacher_class_student_stats; R-GV-08, R-GV-26).
import { useQuery } from '@tanstack/react-query';
import { errorOf, rpc, useDb } from '../../lib/db';
import { Button } from '../../ui/Button';
import { Table, Tag, type Column } from '../../ui/Data';
import { Alert, Spinner, StateView } from '../../ui/Feedback';
import { NARROW_TABLE, useMedia } from '../../ui/useMedia';
import { ClassStudentCards } from './ClassStudentCards';
import {
  pointText,
  studentRows,
  trendTag,
  viDecimals,
  type StudentRow,
} from './classStudentsLogic';
import { scoredRows, type ReviewTrendRow } from './reviewChartLogic';
import { ReviewTrendChart } from './ReviewTrendChart';
import { useClassStudentStats } from './useClassStudentStats';

/** Số buổi gần nhất đưa lên biểu đồ (khung GV2-05 vẽ bảy buổi cho vừa màn điện thoại). */
const CHART_SESSIONS = 7; // allow-number: số điểm trên trục ngang, chỉ để hiển thị
/** Mã cảnh báo của app.student_attention thuộc về điểm nhận xét. */
const REVIEW_ATTENTION = 'NHAN_XET_GIAM';

const columns: Column<StudentRow>[] = [
  {
    key: 'name',
    header: 'Học sinh',
    primary: true,
    cell: (s) => (
      <span className="font-semibold">
        {s.no}. {s.full_name}
      </span>
    ),
  },
  {
    key: 'review',
    header: 'Điểm TB nhận xét',
    numeric: true,
    cell: (s) => pointText(s.review_avg),
  },
  {
    key: 'trend',
    header: 'Xu hướng',
    cell: (s) => {
      const t = trendTag(s.trend, s.trend_diff);
      return t ? <Tag tone={t.tone}>{t.label}</Tag> : '—';
    },
  },
  {
    key: 'attention',
    header: 'Cần chú ý',
    cell: (s) => {
      const found = s.attention.filter((a) => a.code === REVIEW_ATTENTION);
      return found.length === 0
        ? '—'
        : found.map((a) => (
            <Tag key={a.code} tone="warning" icon="warning">
              {viDecimals(a.text)}
            </Tag>
          ));
    },
  },
];

/** Khối biểu đồ điểm nhận xét cả lớp: dùng ở Tổng quan và tab Nhận xét. */
export function ClassReviewTrend({ classId }: { classId: string }) {
  const supabase = useDb();
  const trend = useQuery({
    queryKey: ['gv-class-review-trend', classId],
    queryFn: () =>
      rpc<{ rows: ReviewTrendRow[] }>(supabase, 'teacher_class_review_trend', {
        p_class_id: classId,
        p_limit: CHART_SESSIONS,
      }),
  });
  const points = scoredRows(trend.data?.rows ?? []);
  return (
    <section aria-labelledby="gv11-nx-lop" className="flex flex-col gap-2">
      <div className="flex flex-wrap items-baseline justify-between gap-2">
        <h2 id="gv11-nx-lop" className="text-h4">
          Điểm TB nhận xét cả lớp
        </h2>
        <p className="text-caption text-fg-muted">3 nhóm, theo buổi</p>
      </div>
      {trend.isPending ? (
        <Spinner />
      ) : trend.isError ? (
        <div className="flex flex-col gap-2">
          <Alert tone="danger">{errorOf(trend.error).message}</Alert>
          <div>
            <Button onClick={() => void trend.refetch()}>Thử lại</Button>
          </div>
        </div>
      ) : points.length === 0 ? (
        <p className="text-body text-fg-muted">Chưa có buổi nào có điểm nhận xét.</p>
      ) : (
        <ReviewTrendChart rows={points} />
      )}
    </section>
  );
}

export function ClassReviewTab({
  classId,
  students,
}: {
  classId: string;
  students: { student_id: string; full_name: string }[];
}) {
  const stats = useClassStudentStats(classId);
  const narrow = useMedia(NARROW_TABLE);
  if (stats.isError)
    return (
      <div className="flex flex-col gap-3">
        <Alert tone="danger">{errorOf(stats.error).message}</Alert>
        <div>
          <Button onClick={() => void stats.refetch()}>Thử lại</Button>
        </div>
      </div>
    );
  const rows = studentRows(stats.data?.rows ?? [], students);
  const cards = narrow && (stats.isPending || rows.length > 0);
  return (
    <div className="flex flex-col gap-4">
      <ClassReviewTrend classId={classId} />
      <section aria-labelledby="gv11-nx-hs" className="flex flex-col gap-2">
        <h2 id="gv11-nx-hs" className="text-h4">
          Học sinh
        </h2>
        {cards ? (
          <ClassStudentCards
            label="Điểm TB nhận xét theo học sinh"
            rows={rows}
            loading={stats.isPending}
            fields={(r) => {
              const t = trendTag(r.trend, r.trend_diff);
              return [
                ['Điểm TB nhận xét', pointText(r.review_avg)],
                ['Xu hướng', t ? <Tag tone={t.tone}>{t.label}</Tag> : '—'],
              ];
            }}
            extra={(r) =>
              r.attention
                .filter((a) => a.code === REVIEW_ATTENTION)
                .map((a) => (
                  <div key={a.code}>
                    <Tag tone="warning" icon="warning">
                      {viDecimals(a.text)}
                    </Tag>
                  </div>
                ))
            }
          />
        ) : (
          <Table<StudentRow>
            caption="Điểm TB nhận xét theo học sinh"
            columns={columns}
            rows={rows}
            rowKey={(s) => s.student_id}
            rowLabel={(s) => s.full_name}
            loading={stats.isPending}
            empty={
              <StateView kind="empty" title="Lớp chưa có học sinh" headingLevel={2}>
                Khi có học sinh xếp lớp, danh sách sẽ hiện ở đây.
              </StateView>
            }
          />
        )}
        <p className="text-caption text-fg-muted">
          Xu hướng so Điểm TB nhận xét của các buổi gần nhất với cùng số buổi ngay trước đó.
        </p>
      </section>
    </div>
  );
}
