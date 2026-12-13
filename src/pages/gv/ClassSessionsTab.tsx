// GV2-05 Chi tiết lớp, tab «Buổi học» (canvas GV11 13/12): mọi buổi của lớp (app.teacher_class_overview, tối đa 100 buổi mới nhất);
// bấm một dòng: buổi Hoàn thành mở Điểm danh (chỉ xem), buổi Nháp / Đã chốt mở màn Buổi dạy («chưa đến giờ»). Không còn ngăn «Nhận xét ·
// Buổi n» của bản 02/12; xem nhận xét từng em ở màn Chấm nhận xét của buổi (R-GV-04, R-GV-02, R-GV-03 do máy chủ quyết).
import { useQuery } from '@tanstack/react-query';
import { Link, useNavigate } from 'react-router';
import { useFromState } from '../../layout/crumbTrail';
import { rpc, useDb } from '../../lib/db';
import { vnDayBounds } from '../../lib/vnDay';
import { Table, Tag, type Column } from '../../ui/Data';
import { StateView } from '../../ui/Feedback';
import { sessionPath, type ClassOverview } from './classOverviewLogic';
import { labelIcon, sessionCrumb, sessionCrumbDay, statusTag } from './scheduleLogic';
import { classSessionRange } from './classSessionsLogic';
import { hhmm, type MySessionsResult } from './todayLogic';

type Session = ClassOverview['sessions'][number];

const PAGE_SIZE = 100; // allow-number: trần phân trang của app.teacher_my_sessions

export function ClassSessionsTab({ classId, sessions }: { classId: string; sessions: Session[] }) {
  const navigate = useNavigate();
  const from = useFromState();
  const supabase = useDb();
  // V1 (Ra soát 13/12): buổi do giáo viên khác dạy không mở được (máy chủ cấm). Biết buổi nào của mình từ app.teacher_my_sessions (cùng
  // lời gọi và bộ nhớ đệm với khối «Buổi học» ở Tổng quan). Ngoài khoảng ngày đã tải thì không kết luận, giữ dòng bấm được.
  const range = classSessionRange(vnDayBounds().dateKey);
  const mine = useQuery({
    queryKey: ['gv-class-sessions', classId, range.from],
    retry: false,
    queryFn: () =>
      rpc<MySessionsResult>(supabase, 'teacher_my_sessions', {
        p_class_id: classId,
        p_from: range.from,
        p_to: range.to,
        p_limit: PAGE_SIZE,
      }),
  });
  const mineIds = mine.data ? new Set(mine.data.rows.map((r) => r.session_id)) : null;
  const byOther = (s: Session) =>
    mineIds !== null &&
    s.session_date >= range.from &&
    s.session_date <= range.to &&
    !mineIds.has(s.id);
  const columns: Column<Session>[] = [
    {
      key: 'session',
      header: 'Buổi',
      primary: true,
      cell: (s) =>
        byOther(s) ? (
          <span className="font-semibold text-fg-muted">
            {s.session_no ? `Buổi ${s.session_no}` : (s.type_name ?? 'Buổi')}
          </span>
        ) : (
          <Link
            to={sessionPath(s)}
            state={from}
            aria-label={`Mở ${sessionCrumb(s)}`}
            className="focus-ring tap inline-flex min-h-11 items-center font-semibold text-link hover:underline sm:min-h-0"
          >
            {s.session_no ? `Buổi ${s.session_no}` : (s.type_name ?? 'Buổi')}
          </Link>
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
        byOther(s) ? (
          <Tag tone="neutral">Buổi do giáo viên khác dạy</Tag>
        ) : s.deadline && s.deadline.code !== 'CON_HAN' ? (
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
        onRowClick={(s) => {
          if (!byOther(s)) void navigate(sessionPath(s), { state: from });
        }}
        empty={
          <StateView kind="empty" title="Lớp chưa có buổi học" headingLevel={2}>
            Buổi học hiện ở đây khi lớp được xếp lịch.
          </StateView>
        }
      />
    </section>
  );
}
