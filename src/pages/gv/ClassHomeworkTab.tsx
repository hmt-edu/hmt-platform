// GV11 tab Bài tập về nhà (artifact, thẻ D-1512): ba ô số cả lớp, bảng MỘT DÒNG MỘT BUỔI GIAO (nội dung, đã nộp x / y, điểm TB, trạng thái, Chấm bài / Xem)
// và khối «Học sinh cần chú ý». Máy chủ tính mọi số (app.teacher_class_homework_by_session, mig 878; R-GV-12: «Không làm» là trạng thái riêng,
// không có điểm, không vào trung bình; R-V2-35: BTVN tuỳ giáo viên, buổi Không giao không đòi chấm).
import { useQuery } from '@tanstack/react-query';
import { Link } from 'react-router';
import { useFromState } from '../../layout/crumbTrail';
import { errorOf, rpc, useDb } from '../../lib/db';
import { Button } from '../../ui/Button';
import { Table, Tag, type Column } from '../../ui/Data';
import { Alert, StateView } from '../../ui/Feedback';
import { GvStatCard } from '../../ui/GvStatCard';
import {
  homeworkStateTag,
  percentText,
  pointText,
  sessionNoText,
  shownText,
  submittedText,
  type HomeworkBySession,
  type HomeworkSessionRow,
} from './classBySessionLogic';
import { studentRows } from './classStudentsLogic';
import { ClassAttention } from './ClassAttention';
import { useClassStudentStats } from './useClassStudentStats';

export function ClassHomeworkTab({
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
    queryKey: ['gv-class-homework-by-session', classId],
    queryFn: () =>
      rpc<HomeworkBySession>(supabase, 'teacher_class_homework_by_session', {
        p_class_id: classId,
      }),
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
  const columns: Column<HomeworkSessionRow>[] = [
    {
      key: 'session',
      header: 'Giao ở buổi',
      primary: true,
      cell: (r) => <span className="font-semibold">{sessionNoText(r.session_no)}</span>,
    },
    { key: 'text', header: 'Nội dung', cell: (r) => r.homework_text ?? '—' },
    { key: 'submitted', header: 'Đã nộp', numeric: true, cell: (r) => submittedText(r) },
    {
      key: 'avg',
      header: 'Điểm TB',
      numeric: true,
      cell: (r) => (r.avg_score === null ? '—' : pointText(r.avg_score)),
    },
    {
      key: 'state',
      header: 'Trạng thái',
      cell: (r) => {
        const t = homeworkStateTag(r.state);
        return <Tag tone={t.tone}>{t.text}</Tag>;
      },
    },
    {
      key: 'open',
      header: '',
      cell: (r) => {
        const grade = r.state === 'CHUA_CHAM_XONG';
        return (
          <Link
            to={`/gv/buoi/${r.session_id}`}
            state={from}
            aria-label={`${grade ? 'Chấm bài' : 'Xem'} ${sessionNoText(r.session_no)}`}
            className="focus-ring font-semibold text-brand-700"
          >
            {grade ? 'Chấm bài' : 'Xem'}
          </Link>
        );
      },
    },
  ];
  return (
    <div className="flex flex-col gap-4">
      <div className="grid items-stretch gap-4 lg:grid-cols-3">
        <GvStatCard
          icon="homework"
          tone="brand"
          iconSide="left"
          label="BTVN hoàn thành"
          value={sum ? percentText(sum.completion_rate) : '—'}
        />
        <GvStatCard
          icon="star"
          tone="info"
          iconSide="left"
          label={sum ? `Điểm BTVN TB (thang ${sum.max_score})` : 'Điểm BTVN TB'}
          value={sum ? pointText(sum.avg_score) : '—'}
        />
        <GvStatCard
          icon="clock"
          tone="warning"
          iconSide="left"
          label="Chưa chấm xong"
          value={sum ? `${sum.sessions_ungraded} buổi` : '—'}
        />
      </div>
      <section aria-labelledby="gv11-btvn-buoi" className="flex flex-col gap-2">
        <h2 id="gv11-btvn-buoi" className="sr-only">
          BTVN theo buổi
        </h2>
        <Table<HomeworkSessionRow>
          caption="BTVN theo buổi"
          columns={columns}
          rows={rows}
          rowKey={(r) => r.session_id}
          rowLabel={(r) => sessionNoText(r.session_no)}
          loading={query.isPending}
          empty={
            <StateView kind="empty" title="Lớp chưa có buổi nào" headingLevel={2}>
              Khi lớp có buổi học, BTVN theo buổi sẽ hiện ở đây.
            </StateView>
          }
        />
        {sum && (
          <p className="text-right text-caption text-fg-muted">
            {shownText(rows.length, query.data?.total ?? rows.length)}
          </p>
        )}
      </section>
      <ClassAttention
        classId={classId}
        rows={studentRows(stats.data?.rows ?? [], students)}
        kind="homework"
      />
    </div>
  );
}
