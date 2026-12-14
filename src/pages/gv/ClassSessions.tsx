// GV2-05 Chi tiết lớp, Tổng quan: hai khối thẻ «Các buổi sắp tới» và «Các buổi đã qua» (artifact GV11): buổi Sắp tới và Đã qua của CHÍNH giáo viên ở lớp này, mỗi dòng mở màn buổi.
// Nhãn do máy chủ tính (app.session_labels qua app.teacher_my_sessions, R-GV-08); buổi chưa tới giờ không có nhãn.
import { useQuery } from '@tanstack/react-query';
import { Link } from 'react-router';
import { useFromState } from '../../layout/crumbTrail';
import { errorOf, rpc, useDb } from '../../lib/db';
import { vnDayBounds } from '../../lib/vnDay';
import { scheduleOfClass } from '../../nav/teacherNav';
import { Button } from '../../ui/Button';
import { Tag } from '../../ui/Data';
import { Alert, Spinner } from '../../ui/Feedback';
import { Icon } from '../../ui/icons';
import { splitSessions } from './classOverviewLogic';
import { fullDayText, sessionChip } from './scheduleLogic';
import { classSessionRange, sessionTitle } from './classSessionsLogic';
import { hhmm, type MySession, type MySessionsResult } from './todayLogic';

/** Số buổi hiện ở mỗi nhóm (khung vẽ ba buổi); xem đủ ở Lịch dạy. */
const SHOWN = 3;
const PAGE_SIZE = 100; // allow-number: trần phân trang của app.teacher_my_sessions

/** Một dòng buổi dạng thẻ (artifact GV11 Tổng quan): ô «Thứ 4 / 16/12», «Buổi 17», giờ và phòng, nhãn, liên kết hành động. */
function SessionRow({ s, room, action }: { s: MySession; room: string; action: string }) {
  const from = useFromState();
  const t = sessionChip(s.status_code);
  const weekday = fullDayText(s.session_date).split(',')[0];
  const day = `${s.session_date.slice(8, 10)}/${s.session_date.slice(5, 7)}`; // allow-number: cắt chuỗi yyyy-mm-dd
  return (
    <li className="border-t border-border first:border-t-0">
      <Link
        to={`/gv/buoi/${s.session_id}`}
        state={from}
        aria-label={sessionTitle(s)}
        className="focus-ring tap flex items-center gap-3 py-3"
      >
        <span className="flex w-14 shrink-0 flex-col items-center rounded-control bg-brand-50 py-1 text-caption font-semibold text-brand-800">
          <span>{weekday}</span>
          <span className="tabular">{day}</span>
        </span>
        <span className="flex min-w-0 flex-1 flex-col">
          <span className="font-semibold">{s.session_no ? `Buổi ${s.session_no}` : 'Buổi'}</span>
          <span className="tabular text-caption text-fg-muted">
            {hhmm(s.start_time)} – {hhmm(s.end_time)}
            {room && ` · Phòng ${room}`}
          </span>
        </span>
        {t && <Tag tone={t.tone}>{t.text}</Tag>}
        <span className="flex shrink-0 items-center gap-1 font-semibold text-brand-700">
          {action}
          <Icon name="chevronRight" size={16} />
        </span>
      </Link>
    </li>
  );
}

export function ClassSessions({ classId, room = '' }: { classId: string; room?: string }) {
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
  // Máy chủ trả theo ngày tăng dần: đảo lại để buổi vừa dạy đứng đầu.
  const blocks = [
    {
      key: 'sap-toi',
      title: 'Các buổi sắp tới',
      icon: 'calendar' as const,
      all: { to: scheduleOfClass(classId), text: 'Xem tất cả lịch' },
      rows: split.upcoming.slice(0, SHOWN),
      action: (s: MySession) => (s.status_code === 'DA_CHOT' ? 'Mở buổi' : 'Xem'),
      none: 'Chưa có buổi sắp tới.',
    },
    {
      key: 'da-qua',
      title: 'Các buổi đã qua',
      icon: 'clock' as const,
      all: { to: `/gv/lop/${classId}?tab=buoi-hoc`, text: 'Xem tất cả' },
      rows: [...split.past].reverse().slice(0, SHOWN),
      action: () => 'Xem chi tiết',
      none: 'Chưa có buổi nào đã qua gần đây.',
    },
  ];
  if (query.isPending) return <Spinner />;
  if (query.isError)
    return (
      <div className="flex flex-col gap-2">
        <Alert tone="danger">{errorOf(query.error).message}</Alert>
        <div>
          <Button onClick={() => void query.refetch()}>Thử lại</Button>
        </div>
      </div>
    );
  return (
    <div className="grid items-stretch gap-5 lg:grid-cols-2">
      {blocks.map((b) => (
        <section
          key={b.key}
          aria-label={b.title}
          className="flex flex-col gap-2 rounded-card border border-border bg-surface p-4"
        >
          <div className="flex items-center justify-between gap-2">
            <h2 className="flex items-center gap-3 text-h4">
              <span
                aria-hidden="true"
                className="flex size-10 items-center justify-center rounded-control bg-brand-50 text-brand-700"
              >
                <Icon name={b.icon} />
              </span>
              {b.title}
            </h2>
            <Link to={b.all.to} className="font-semibold text-brand-700 hover:underline">
              {b.all.text} →
            </Link>
          </div>
          {b.rows.length === 0 ? (
            <p className="text-body text-fg-muted">{b.none}</p>
          ) : (
            <ul>
              {b.rows.map((s) => (
                <SessionRow key={s.session_id} s={s} room={room} action={b.action(s)} />
              ))}
            </ul>
          )}
        </section>
      ))}
    </div>
  );
}
