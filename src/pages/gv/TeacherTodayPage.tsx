// Trang chủ cổng giáo viên (canvas «Cổng Giáo viên» S01, 10/12): tổng quan lớp, ba ô số, «Lịch dạy hôm nay», «Công việc cần xử lý»,
// «Thông báo», «Truy cập nhanh». Máy chủ quyết buổi nào hiện, nhãn và số tiến độ. Không có dòng quá hạn (R-V2-37).
import { useQuery } from '@tanstack/react-query';
import { useEffect, useState, type ReactNode } from 'react';
import { Link } from 'react-router';
import { useAuth } from '../../lib/auth/authContext';
import { errorOf, rpc, useDb } from '../../lib/db';
import { vnDayBounds } from '../../lib/vnDay';
import { Button, ButtonLink } from '../../ui/Button';
import { cn } from '../../ui/cn';
import { Alert, Spinner, StateView } from '../../ui/Feedback';
import { Icon, type IconName } from '../../ui/icons';
import { DEBT_PATH } from '../../nav/teacherNav';
import {
  addDays,
  formatDayHeading,
  hhmm,
  type MySession,
  type MySessionsResult,
} from './todayLogic';
import { GvForbidden } from './GvForbidden';
import { HomeNotices } from './HomeNotices';
import { HomeOverview } from './HomeOverview';
import { HomeTodo } from './HomeTodo';
import { isForbidden } from './forbidden';
import { withClassNames } from './classesLogic';
import { useMyClassList } from './useClassNames';
import {
  focusSessionId,
  homeworkToGrade,
  sessionTarget,
  teachingTotals,
  todayStatus,
  TODAY_STATUS_TEXT,
  type TodayStatus,
} from './homeDashboardLogic';
import { HOME_CARD, HomeCardHead } from './HomeCard';

const ROW_LIMIT = 100; // allow-number: trần số dòng một lần gọi của máy chủ; hai tuần dạy không tới mức này
const BACK_DAYS = 13; // allow-number: xét 14 ngày gần nhất cho việc chưa xong (giới hạn hiển thị, không phải luật)
const TICK_MS = 60_000; // allow-number: làm mới trạng thái buổi mỗi phút (hiển thị)

/** Giờ hiện tại, cập nhật mỗi phút để trạng thái buổi không đứng yên. */
function useNow(): Date {
  const [now, setNow] = useState(() => new Date());
  useEffect(() => {
    const id = window.setInterval(() => setNow(new Date()), TICK_MS);
    return () => window.clearInterval(id);
  }, []);
  return now;
}

export function TeacherTodayPage() {
  const supabase = useDb();
  const now = useNow();
  const todayKey = vnDayBounds().dateKey;
  // Hôm nay gọi riêng (RS-1234): chung một lần gọi 14 ngày thì quá trần số dòng sẽ cắt mất đúng buổi hôm nay.
  const sessionsOf = (from: string, to: string) =>
    rpc<MySessionsResult>(supabase, 'teacher_my_sessions', {
      p_mode: 'NGAY',
      p_from: from,
      p_to: to,
      p_limit: ROW_LIMIT,
    });
  const query = useQuery({
    queryKey: ['gv-home', todayKey],
    queryFn: () => sessionsOf(todayKey, todayKey),
    refetchOnWindowFocus: true,
  });
  // 13 ngày trước: cho ô số bài cần chấm và «Công việc cần xử lý».
  const earlier = useQuery({
    queryKey: ['gv-home-earlier', todayKey],
    queryFn: () => sessionsOf(addDays(todayKey, -BACK_DAYS), addDays(todayKey, -1)),
    refetchOnWindowFocus: true,
  });
  const classes = useMyClassList();
  const { claims } = useAuth();
  const header = (
    <div className="flex flex-col gap-0.5">
      <h1 className="text-h1 short:text-h2">
        {claims?.name ? `Xin chào, ${claims.name}!` : 'Xin chào!'}{' '}
        <span aria-hidden="true">👋</span>
      </h1>
      <p className="flex items-center gap-1.5 text-body text-fg-muted">
        <Icon name="calendar" size={16} />
        {formatDayHeading(todayKey).replace(/ (\d)/, ', $1')}/{todayKey.slice(0, 4)}
      </p>
    </div>
  );

  if (query.isPending || query.isError || earlier.isPending || earlier.isError) {
    const error = query.error ?? earlier.error;
    return (
      <div className="flex flex-col gap-3">
        {header}
        {!error ? (
          <Spinner />
        ) : (
          <>
            {isForbidden(error) ? (
              <GvForbidden kind="today" />
            ) : (
              <Alert tone="danger">{errorOf(error).message}</Alert>
            )}
            <div>
              <Button
                onClick={() => {
                  void query.refetch();
                  void earlier.refetch();
                }}
              >
                Thử lại
              </Button>
            </div>
          </>
        )}
      </div>
    );
  }

  const today = withClassNames(query.data.rows, classes);
  const named = [...withClassNames(earlier.data.rows, classes), ...today];
  const totals = classes ? teachingTotals(classes) : null;
  const cut =
    query.data.total > query.data.rows.length || earlier.data.total > earlier.data.rows.length;
  return (
    <div className="flex flex-col gap-4 short:gap-3">
      {header}
      <HomeOverview todayKey={todayKey} totals={totals} />
      <div className="grid grid-cols-1 gap-4 short:gap-3 sm:grid-cols-3">
        <NumberTile
          to="/gv/lich"
          icon="calendar"
          tone="bg-info-subtle text-info"
          value={today.length}
          label="Buổi dạy hôm nay"
        />
        <NumberTile
          to={DEBT_PATH}
          icon="todo"
          tone="bg-brand-50 text-brand-700"
          value={homeworkToGrade(named, now)}
          label="Bài tập cần chấm"
        />
        <NumberTile
          to="/gv/lop"
          icon="customers"
          tone="bg-success-subtle text-success"
          value={totals?.students ?? '—'}
          label="Học sinh phụ trách"
        />
      </div>
      <div className="grid grid-cols-1 gap-4 short:gap-3 xl:grid-cols-[minmax(0,1.35fr)_minmax(0,1fr)]">
        <div className="min-w-0">
          <TodaySchedule rows={today} now={now} />
        </div>
        <div className="min-w-0">
          <HomeTodo sessions={named} cut={cut} todayKey={todayKey} now={now} />
        </div>
        <div className="min-w-0">
          <HomeNotices />
        </div>
        <div className="min-w-0">
          <QuickLinks />
        </div>
      </div>
    </div>
  );
}

function NumberTile({
  to,
  icon,
  tone,
  value,
  label,
}: {
  /** Không có đích (màn đã gỡ) thì ô không bấm được. */
  to?: string;
  icon: IconName;
  tone: string;
  value: number | string;
  label: string;
}) {
  const box = cn('flex items-center gap-4 rounded-card p-4 short:p-2', tone);
  const body = (
    <>
      <span className="flex size-13 shrink-0 items-center justify-center rounded-box bg-surface short:size-10">
        <Icon name={icon} />
      </span>
      <span className="min-w-0 flex-1 text-fg">
        <span className="block font-display text-h1 tabular short:text-h2">{value}</span>
        <span className="block text-body">{label}</span>
      </span>
    </>
  );
  if (!to) return <div className={box}>{body}</div>;
  return (
    <Link to={to} className={cn(box, 'focus-ring hover:shadow-1')}>
      {body}
      <span
        aria-hidden="true"
        className="flex size-6 shrink-0 items-center justify-center self-start rounded-full bg-surface"
      >
        <Icon name="arrowRight" size={16} />
      </span>
    </Link>
  );
}

/** Biểu tượng trước chữ trong chip trạng thái (artifact S01: đồng hồ cho «Còn thiếu», «Chưa bắt đầu»; mặt trời cho «Sắp diễn ra»). */
const STATUS_ICON: Record<TodayStatus, IconName> = {
  xong: 'check',
  da_du: 'check',
  con_thieu: 'clock',
  dang: 'starting',
  sap: 'starting',
  chua: 'clock',
  khac: 'clock',
};

const STATUS_CLASS: Record<Exclude<TodayStatus, 'khac'>, string> = {
  xong: 'bg-success-subtle text-on-success-subtle',
  da_du: 'bg-success-subtle text-on-success-subtle',
  con_thieu: 'bg-warning-subtle text-on-warning-subtle',
  dang: 'bg-success-subtle text-on-success-subtle',
  sap: 'bg-success-subtle text-on-success-subtle',
  chua: 'bg-surface-subtle text-fg-label',
};

function TodaySchedule({ rows, now }: { rows: MySession[]; now: Date }) {
  const focus = focusSessionId(rows, now);
  return (
    <section aria-labelledby="gv-sessions" className={HOME_CARD}>
      <HomeCardHead
        id="gv-sessions"
        icon="calendar"
        tone="info"
        title="Lịch dạy hôm nay"
        link={{ to: '/gv/lich', text: 'Xem tất cả' }}
      />
      {rows.length === 0 ? (
        <div className="flex flex-1 items-center justify-center">
          <StateView
            kind="empty"
            title="Hôm nay không có buổi dạy."
            headingLevel={2}
            actions={<ButtonLink to="/gv/lich">Xem lịch dạy</ButtonLink>}
          />
        </div>
      ) : (
        <ul className="flex flex-1 flex-col divide-y divide-border">
          {rows.map((s) => {
            const status = todayStatus(s, now, focus);
            const students = s.progress?.attendance_total;
            const on = s.session_id === focus;
            return (
              <li
                key={s.session_id}
                className={cn(
                  'flex flex-1 flex-wrap items-center gap-x-4 gap-y-2 border-l-[3px] py-3 pr-1 pl-3 short:py-1',
                  on ? 'border-brand-600 bg-brand-50' : 'border-border',
                )}
              >
                <span className="w-28 shrink-0 font-semibold tabular">
                  {hhmm(s.start_time)} – {hhmm(s.end_time)}
                </span>
                <span className="flex min-w-40 flex-1 flex-wrap items-center gap-x-2 gap-y-1">
                  <span className="min-w-0">
                    <span className="block font-semibold" title={s.class_code}>
                      {s.class_name ?? s.subject_name ?? s.class_code}
                    </span>
                    <span className="block text-caption text-fg-muted">
                      {[s.branch_name, students === undefined ? null : `${students} học sinh`]
                        .filter(Boolean)
                        .join(' · ')}
                    </span>
                  </span>
                  <span
                    className={cn(
                      'inline-flex items-center gap-1 rounded-full px-2.5 py-0.5 text-caption font-semibold',
                      status === 'khac' ? 'bg-surface-subtle text-fg-label' : STATUS_CLASS[status],
                    )}
                  >
                    <Icon name={STATUS_ICON[status]} size={16} />
                    {status === 'khac' ? (s.status_name ?? 'Nháp') : TODAY_STATUS_TEXT[status]}
                  </span>
                </span>
                <ButtonLink to={sessionTarget(s, now)} variant={on ? 'primary' : 'secondary'}>
                  Vào lớp
                </ButtonLink>
              </li>
            );
          })}
        </ul>
      )}
    </section>
  );
}

function QuickLinks() {
  const items: { to: string; icon: IconName; label: string; tone: string }[] = [
    { to: '/gv/lich', icon: 'customers', label: 'Lịch dạy', tone: 'bg-success-subtle' },
    { to: DEBT_PATH, icon: 'todo', label: 'Việc nợ', tone: 'bg-brand-50' },
  ];
  return (
    <section aria-labelledby="gv-quick" className={HOME_CARD}>
      <HomeCardHead id="gv-quick" icon="bolt" title="Truy cập nhanh" />
      <ul className="grid flex-1 grid-cols-2 gap-3 short:gap-2">
        {items.map((i): ReactNode => (
          <li key={i.to} className="flex">
            <Link
              to={i.to}
              className={cn(
                'focus-ring flex w-full flex-col items-center justify-center gap-1 rounded-box p-4 font-semibold hover:shadow-1 short:p-2',
                i.tone,
              )}
            >
              <Icon name={i.icon} />
              {i.label}
            </Link>
          </li>
        ))}
      </ul>
    </section>
  );
}
