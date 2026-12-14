// GV11 tab Nhận xét (artifact, thẻ D-1512): ba ô số cả lớp, bảng MỘT DÒNG MỘT BUỔI (đã nhận xét x / y, điểm ba nhóm Thái độ, Kiến thức, Kỹ năng)
// và khối «Học sinh cần chú ý». Máy chủ tính mọi số (app.teacher_class_review_by_session, mig 878; R-V2-19, R-V2-20, R-GV-08).
import { useQuery } from '@tanstack/react-query';
import { Link } from 'react-router';
import { useFromState } from '../../layout/crumbTrail';
import { errorOf, rpc, useDb } from '../../lib/db';
import { Button } from '../../ui/Button';
import { Table, Tag, type Column } from '../../ui/Data';
import { Alert, StateView } from '../../ui/Feedback';
import { GvStatCard } from '../../ui/GvStatCard';
import {
  dmyText,
  missingNote,
  pointText,
  reviewedText,
  reviewedTone,
  sessionNoText,
  shownText,
  type ReviewBySession,
  type ReviewSessionRow,
} from './classBySessionLogic';
import { studentRows } from './classStudentsLogic';
import { ClassAttention } from './ClassAttention';
import { REVIEW_SCORE_MAX } from './reviewChartLogic';
import { useClassStudentStats } from './useClassStudentStats';

export function ClassReviewTab({
  classId,
  students,
}: {
  classId: string;
  students: { student_id: string; full_name: string }[];
}) {
  const supabase = useDb();
  const from = useFromState();
  const stats = useClassStudentStats(classId);
  const query = useQuery({
    queryKey: ['gv-class-review-by-session', classId],
    queryFn: () =>
      rpc<ReviewBySession>(supabase, 'teacher_class_review_by_session', { p_class_id: classId }),
    refetchOnWindowFocus: true,
  });
  if (query.isError)
    return (
      <div className="flex flex-col gap-3">
        <Alert tone="danger">{errorOf(query.error).message}</Alert>
        <div>
          <Button onClick={() => void query.refetch()}>Thử lại</Button>
        </div>
      </div>
    );
  const sum = query.data?.summary;
  const rows = query.data?.rows ?? [];
  const columns: Column<ReviewSessionRow>[] = [
    {
      key: 'session',
      header: 'Buổi',
      primary: true,
      cell: (r) => <span className="font-semibold">{sessionNoText(r.session_no)}</span>,
    },
    { key: 'date', header: 'Ngày', cell: (r) => dmyText(r.session_date) },
    {
      key: 'done',
      header: 'Đã nhận xét',
      cell: (r) => <Tag tone={reviewedTone(r)}>{reviewedText(r)}</Tag>,
    },
    // R-V2-20: buổi Kiểm tra không có điểm ba nhóm.
    { key: 'attitude', header: 'Thái độ', numeric: true, cell: (r) => pointText(r.THAI_DO) },
    { key: 'knowledge', header: 'Kiến thức', numeric: true, cell: (r) => pointText(r.TIEP_THU) },
    { key: 'skill', header: 'Kỹ năng', numeric: true, cell: (r) => pointText(r.VAN_DUNG) },
    {
      key: 'open',
      header: '',
      cell: (r) => (
        <Link
          to={`/gv/buoi/${r.session_id}`}
          state={from}
          aria-label={`Xem ${sessionNoText(r.session_no)}`}
          className="focus-ring font-semibold text-brand-700"
        >
          Xem
        </Link>
      ),
    },
  ];
  const note = missingNote(rows);
  return (
    <div className="flex flex-col gap-4">
      <div className="grid items-stretch gap-4 lg:grid-cols-3">
        <GvStatCard
          icon="star"
          tone="brand"
          iconSide="left"
          label="Điểm nhận xét TB lớp"
          value={sum ? `${pointText(sum.review_avg)} / ${REVIEW_SCORE_MAX}` : '—'}
        />
        <GvStatCard
          icon="check"
          tone="success"
          iconSide="left"
          label="Buổi đã nhận xét đủ"
          value={sum ? `${sum.sessions_reviewed} / ${sum.sessions_total}` : '—'}
        />
        <GvStatCard
          icon="alert"
          tone="danger"
          iconSide="left"
          label="Học sinh có điểm giảm"
          value={sum ? `${sum.students_declining} em` : '—'}
        />
      </div>
      <section aria-labelledby="gv11-nx-buoi" className="flex flex-col gap-2">
        <h2 id="gv11-nx-buoi" className="sr-only">
          Nhận xét theo buổi
        </h2>
        <Table<ReviewSessionRow>
          caption="Nhận xét theo buổi"
          columns={columns}
          rows={rows}
          rowKey={(r) => r.session_id}
          rowLabel={(r) => sessionNoText(r.session_no)}
          loading={query.isPending}
          empty={
            <StateView kind="empty" title="Lớp chưa có buổi nào" headingLevel={2}>
              Khi lớp có buổi học, nhận xét theo buổi sẽ hiện ở đây.
            </StateView>
          }
        />
        {sum && (
          <div className="flex flex-wrap justify-between gap-2 text-caption text-fg-muted">
            <span>
              Đã nhận xét đủ {sum.sessions_reviewed} / {sum.sessions_total} buổi
              {note && ` · ${note}`}
            </span>
            <span>{shownText(rows.length, query.data?.total ?? rows.length)}</span>
          </div>
        )}
      </section>
      <ClassAttention
        classId={classId}
        rows={studentRows(stats.data?.rows ?? [], students)}
        kind="review"
      />
    </div>
  );
}
