// GV2-05 Chi tiết lớp, Tổng quan, khối «Buổi học» (ảnh điện thoại GV2-05_dt_chi_tiet_lop): buổi Sắp tới và Đã qua của CHÍNH giáo viên ở lớp này, mỗi dòng mở màn buổi.
// Nhãn do máy chủ tính (app.session_labels qua app.teacher_my_sessions, R-GV-08); buổi chưa tới giờ không có nhãn.
import { useQuery } from '@tanstack/react-query';
import { Link } from 'react-router';
import { useFromState } from '../../layout/crumbTrail';
import { errorOf, rpc, useDb } from '../../lib/db';
import { vnDayBounds } from '../../lib/vnDay';
import { scheduleOfClass } from '../../nav/teacherNav';
import { Button, ButtonLink } from '../../ui/Button';
import { Table, Tag, type Column } from '../../ui/Data';
import { Alert, Spinner } from '../../ui/Feedback';
import { Icon } from '../../ui/icons';
import { NARROW_TABLE, useMedia } from '../../ui/useMedia';
import { splitSessions } from './classOverviewLogic';
import { sessionCrumbDay as dayText } from './scheduleLogic';
import { classSessionRange, sessionTitle } from './classSessionsLogic';
import { labelIcon } from './scheduleLogic';
import { hhmm, type MySession, type MySessionsResult } from './todayLogic';

/** Số buổi hiện ở mỗi nhóm (khung vẽ ba buổi); xem đủ ở Lịch dạy. */
const SHOWN = 3;
const PAGE_SIZE = 100; // allow-number: trần phân trang của app.teacher_my_sessions

/** Máy tính: bảng «Ngày | Giờ | Buổi | Nhãn» (khung GV2-05_chi_tiet_lop, A4). Điện thoại: mỗi buổi một dòng bấm được cả dòng (ảnh GV2-05_dt_chi_tiet_lop). */
function Rows({
  name,
  sessions,
  labelled,
}: {
  name: string;
  sessions: MySession[];
  labelled: boolean;
}) {
  // Mở buổi từ lớp: đường dẫn nối tiếp «Lớp học › <tên lớp> › …» (G3).
  const from = useFromState();
  const narrow = useMedia(NARROW_TABLE);
  const tags = (s: MySession) =>
    labelled && s.labels?.length ? (
      <span className="flex flex-wrap gap-1">
        {s.labels.map((l) => (
          <Tag key={l.code} tone={l.tone} icon={labelIcon(l)}>
            {l.text}
          </Tag>
        ))}
      </span>
    ) : null;
  if (narrow)
    return (
      <ul
        aria-label={`Buổi ${name.toLowerCase()}`}
        className="flex flex-col divide-y divide-border rounded-card border border-border bg-surface"
      >
        {sessions.map((s) => (
          <li key={s.session_id}>
            <Link
              to={`/gv/buoi/${s.session_id}`}
              state={from}
              className="focus-ring tap flex items-center gap-2 p-3"
            >
              <span className="flex min-w-0 flex-1 flex-col items-start gap-1">
                <span className="font-semibold">{sessionTitle(s)}</span>
                <span className="tabular text-fg-muted">
                  {hhmm(s.start_time)}–{hhmm(s.end_time)}
                </span>
                {tags(s)}
              </span>
              <Icon name="chevronRight" size={16} />
            </Link>
          </li>
        ))}
      </ul>
    );
  const columns: Column<MySession>[] = [
    { key: 'date', header: 'Ngày', cell: (s) => dayText(s.session_date) },
    { key: 'time', header: 'Giờ', cell: (s) => `${hhmm(s.start_time)}–${hhmm(s.end_time)}` },
    {
      key: 'session',
      header: 'Buổi',
      primary: true,
      cell: (s) => (
        <Link
          to={`/gv/buoi/${s.session_id}`}
          state={from}
          aria-label={sessionTitle(s)}
          className="focus-ring tap inline-flex min-h-11 items-center font-semibold text-link hover:underline sm:min-h-0"
        >
          {s.session_no ? `Buổi ${s.session_no}` : 'Buổi'}
        </Link>
      ),
    },
    {
      key: 'labels',
      header: 'Nhãn',
      cell: (s) => tags(s) ?? '—',
    },
  ];
  return (
    <Table
      caption={`Buổi ${name.toLowerCase()}`}
      columns={columns}
      rows={sessions}
      rowKey={(s) => s.session_id}
      rowLabel={sessionTitle}
      empty={null}
    />
  );
}

export function ClassSessions({ classId }: { classId: string }) {
  const supabase = useDb();
  const range = classSessionRange(vnDayBounds().dateKey);
  const query = useQuery({
    queryKey: ['gv-class-sessions', classId, range.from],
    queryFn: () =>
      rpc<MySessionsResult>(supabase, 'teacher_my_sessions', {
        p_class_id: classId,
        p_from: range.from,
        p_to: range.to,
        p_limit: PAGE_SIZE,
      }),
    refetchOnWindowFocus: true,
  });
  const split = splitSessions(query.data?.rows ?? [], new Date());
  const groups = [
    {
      name: 'Sắp tới',
      rows: split.upcoming.slice(0, SHOWN),
      labelled: false,
      none: 'Chưa có buổi sắp tới.',
    },
    // Máy chủ trả theo ngày tăng dần: đảo lại để buổi vừa dạy đứng đầu.
    {
      name: 'Đã qua',
      rows: [...split.past].reverse().slice(0, SHOWN),
      labelled: true,
      none: 'Chưa có buổi nào đã qua gần đây.',
    },
  ];
  return (
    <section
      aria-labelledby="gv11-buoi"
      className="flex h-full flex-1 flex-col gap-2 rounded-control border border-border bg-surface p-3"
    >
      <h2 id="gv11-buoi" className="text-h4">
        Buổi học
      </h2>
      {query.isPending ? (
        <Spinner />
      ) : query.isError ? (
        <div className="flex flex-col gap-2">
          <Alert tone="danger">{errorOf(query.error).message}</Alert>
          <div>
            <Button onClick={() => void query.refetch()}>Thử lại</Button>
          </div>
        </div>
      ) : (
        groups.map((g) => (
          <div key={g.name} className="flex flex-col gap-1">
            <h3 className="text-caption font-semibold text-fg-muted">{g.name}</h3>
            {g.rows.length === 0 ? (
              <p className="text-body text-fg-muted">{g.none}</p>
            ) : (
              <Rows name={g.name} sessions={g.rows} labelled={g.labelled} />
            )}
          </div>
        ))
      )}
      <p className="text-caption text-fg-muted">Chỉ gồm buổi thầy cô dạy hoặc trợ giảng.</p>
      <div>
        <ButtonLink
          to={scheduleOfClass(classId)}
          icon="chevronRight"
          className="max-sm:w-full max-sm:justify-center"
        >
          Xem tất cả trong Lịch dạy
        </ButtonLink>
      </div>
    </section>
  );
}
