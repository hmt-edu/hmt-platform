// GV2-05 Chi tiết lớp, tab Nhận xét (ảnh điện thoại GV2-05_dt_tab_nhan_xet): điểm nhận xét cả lớp theo ba nhóm (ClassGroupBlock) và mỗi em một dòng (điểm, xu hướng, cảnh báo giảm điểm).
// Máy chủ quyết quyền xem và tính mọi số (app.teacher_class_review_trend, app.teacher_class_student_stats; R-GV-08, R-GV-26).
import { errorOf } from '../../lib/db';
import { Button } from '../../ui/Button';
import { Table, Tag, type Column } from '../../ui/Data';
import { Alert, StateView } from '../../ui/Feedback';
import { NARROW_TABLE, useMedia } from '../../ui/useMedia';
import { ClassStudentCards } from './ClassStudentCards';
import {
  pointText,
  studentRows,
  trendTag,
  viDecimals,
  type StudentRow,
} from './classStudentsLogic';
import { ClassGroupBlock } from './ClassGroupBars';
import { ClassAttention } from './ClassAttention';
import { useClassStudentStats } from './useClassStudentStats';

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
      {/* Artifact GV11: điểm nhận xét cả lớp theo ba nhóm, thanh màu theo mức (thay biểu đồ đường vỡ khi dữ liệu thưa). */}
      <div className="grid items-stretch gap-4 lg:grid-cols-3">
        <ClassGroupBlock classId={classId} group="THAI_DO" />
        <ClassGroupBlock classId={classId} group="TIEP_THU" />
        <ClassGroupBlock classId={classId} group="VAN_DUNG" />
      </div>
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
      <ClassAttention classId={classId} rows={rows} kind="review" />
    </div>
  );
}
