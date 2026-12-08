// GV2-05 Chi tiết lớp, tab «Buổi học» (anh yêu cầu, duyệt 02/12, C1): mọi buổi của lớp (app.teacher_class_overview, tối đa 100 buổi
// mới nhất); bấm một buổi mở ngăn bên phải xem nhận xét từng em, chỉ đọc. Quyền xem phiếu do máy chủ quyết (app.review_grading_sheet);
// em vắng không chấm (R-GV-04), chưa có điểm không phải điểm 0 (R-GV-02), trung bình do máy chủ tính (R-GV-03).
import { useState } from 'react';
import { useFromState } from '../../layout/crumbTrail';
import { errorOf, FORBIDDEN_CODE } from '../../lib/db';
import { Button, ButtonLink } from '../../ui/Button';
import { Table, Tag, type Column } from '../../ui/Data';
import { Alert, Spinner, StateView } from '../../ui/Feedback';
import { Drawer } from '../../ui/Overlays';
import type { ClassOverview } from './classOverviewLogic';
import { pointText } from './classStudentsLogic';
import { PRESENT_CODES, type ReviewStudent } from './review';
import { labelIcon, sessionCrumb, sessionCrumbDay, statusTag } from './scheduleLogic';
import { hhmm } from './todayLogic';
import { useReviewSheet } from './useReview';

type Session = ClassOverview['sessions'][number];

export function ClassSessionsTab({ sessions }: { sessions: Session[] }) {
  const [open, setOpen] = useState<Session | null>(null);
  const columns: Column<Session>[] = [
    {
      key: 'session',
      header: 'Buổi',
      primary: true,
      cell: (s) => (
        <button
          type="button"
          aria-label={`Xem nhận xét ${sessionCrumb(s)}`}
          onClick={() => setOpen(s)}
          className="focus-ring tap inline-flex min-h-11 items-center font-semibold text-link hover:underline sm:min-h-0"
        >
          {s.session_no ? `Buổi ${s.session_no}` : (s.type_name ?? 'Buổi')}
        </button>
      ),
    },
    { key: 'date', header: 'Ngày', cell: (s) => sessionCrumbDay(s.session_date) },
    { key: 'time', header: 'Giờ', cell: (s) => `${hhmm(s.start_time)}–${hhmm(s.end_time)}` },
    {
      key: 'status',
      header: 'Trạng thái',
      cell: (s) => {
        const t = statusTag(s.status_code);
        return t ? (
          <Tag tone={t.tone} icon={t.icon}>
            {t.text}
          </Tag>
        ) : (
          '—'
        );
      },
    },
    {
      // F2 (migration 809): cùng một nguồn «Hạn hoàn tất» với Lịch dạy; «Trễ hạn» chỉ cho buổi đã đóng dấu, buổi chưa xong là «Quá hạn».
      key: 'labels',
      header: 'Nhãn',
      cell: (s) =>
        s.deadline && s.deadline.code !== 'CON_HAN' ? (
          <Tag tone={s.deadline.tone} icon={labelIcon(s.deadline)}>
            {s.deadline.text}
          </Tag>
        ) : (
          '—'
        ),
    },
  ];
  return (
    <section aria-labelledby="gv11-moi-buoi" className="flex flex-col gap-2">
      <h2 id="gv11-moi-buoi" className="text-h4">
        Mọi buổi của lớp
      </h2>
      <Table
        caption="Mọi buổi của lớp"
        columns={columns}
        rows={sessions}
        rowKey={(s) => s.id}
        rowLabel={sessionCrumb}
        onRowClick={setOpen}
        empty={
          <StateView kind="empty" title="Lớp chưa có buổi học" headingLevel={2}>
            Buổi học hiện ở đây khi lớp được xếp lịch.
          </StateView>
        }
      />
      <Drawer
        open={open !== null}
        onOpenChange={(next) => !next && setOpen(null)}
        title={open ? `Nhận xét · ${sessionCrumb(open)}` : 'Nhận xét buổi'}
        side="right"
      >
        {open && <SessionReviews sessionId={open.id} />}
      </Drawer>
    </section>
  );
}

function SessionReviews({ sessionId }: { sessionId: string }) {
  const query = useReviewSheet(sessionId);
  const from = useFromState();
  if (query.isPending) return <Spinner />;
  if (query.isError) {
    const error = errorOf(query.error);
    return error.code === FORBIDDEN_CODE ? (
      <StateView kind="forbidden" title="Bạn không xem được buổi này" headingLevel={2}>
        Giáo viên và trợ giảng chỉ xem nhận xét của buổi mình được phân công.
      </StateView>
    ) : (
      <div className="flex flex-col gap-2">
        <Alert tone="danger">{error.message}</Alert>
        <div>
          <Button onClick={() => void query.refetch()}>Thử lại</Button>
        </div>
      </div>
    );
  }
  const { session, students } = query.data;
  return (
    <div className="flex flex-col gap-3">
      <div>
        <ButtonLink to={`/gv/buoi/${sessionId}`} state={from}>
          Mở buổi
        </ButtonLink>
      </div>
      {session.review_form === 'DIEM' ? (
        <p className="text-body text-fg-muted">
          Buổi kiểm tra chấm bằng điểm: mở buổi để xem điểm.
        </p>
      ) : students.length === 0 ? (
        <p className="text-body text-fg-muted">Buổi chưa có danh sách học sinh.</p>
      ) : (
        <ul aria-label="Nhận xét từng em" className="flex flex-col gap-2">
          {students.map((s) => (
            <StudentReview key={s.student_id} student={s} />
          ))}
        </ul>
      )}
    </div>
  );
}

function StudentReview({ student: s }: { student: ReviewStudent }) {
  const present = s.attendance_code !== null && PRESENT_CODES.includes(s.attendance_code);
  return (
    <li className="flex flex-col gap-1 rounded-control border border-border p-3">
      <p className="flex flex-wrap items-center justify-between gap-2">
        <span className="font-semibold">{s.full_name}</span>
        <Tag>{s.attendance_name ?? 'Chưa điểm danh'}</Tag>
      </p>
      {!present ? (
        s.attendance_code !== null && (
          <p className="text-caption text-fg-muted">Em vắng, không chấm.</p>
        )
      ) : (
        <>
          <p className="text-body">
            Điểm TB nhận xét:{' '}
            <strong className="tabular">
              {s.average === null ? 'Chưa có điểm' : pointText(s.average)}
            </strong>
          </p>
          {s.comment && <p className="text-body">Lời nhắn cho phụ huynh: {s.comment}</p>}
          {s.improvement && <p className="text-body">Định hướng cải thiện: {s.improvement}</p>}
        </>
      )}
    </li>
  );
}
