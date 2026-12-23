// Trang chủ cổng giáo viên (canvas «Cổng Giáo viên» S01, 10/12): tổng quan lớp, «Lịch dạy hôm nay», «Công việc cần xử lý»,
// «Thông báo», «Truy cập nhanh». Máy chủ quyết buổi nào hiện, nhãn và số tiến độ. Không có dòng quá hạn (R-V2-37).
// Phương án A (Chat 20:07 16/12): laptop ba cột Lịch dạy | Công việc | Thông báo + Truy cập nhanh.
// Laptop (Chat 23:18, 23:20 15/12): cả trang vừa MỘT màn, không cuộn trang ở 1366×768 và 1470×956; hàng khối dưới chiếm hết phần còn
// lại, danh sách trong khối cuộn riêng, đầu khối đứng yên. Điện thoại giữ cuộn trang bình thường. Bỏ hàng ba ô số (Chat 23:24, anh
// 23:19): «Bài tập cần chấm» đã là dòng «BTVN buổi trước cần chấm» của Công việc cần xử lý.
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
      <h1 className="text-h1">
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
    // Laptop rộng: trang cao đúng một màn (trừ đệm trên dưới của khung, lg:p-5) để hàng khối dưới lấy hết phần còn lại.
    <div className="flex flex-col gap-4 xl:h-[calc(100dvh-2.5rem)] xl:min-h-0">
      <div className="shrink-0">{header}</div>
      {/* Bọc lại: khung thẻ chung cao h-full, đặt thẳng trong cột cao cố định thì sẽ giãn ra cả màn. */}
      <div className="shrink-0">
        <HomeOverview todayKey={todayKey} totals={totals} />
      </div>
      {/* Phương án A (Chat 20:07 16/12): ba cột cao bằng nhau, chiếm hết phần còn lại của màn: Lịch dạy | Công việc | Thông báo trên,
          Truy cập nhanh dưới (theo artifact S01, chỉ bỏ ba ô màu). Danh sách trong khối cuộn riêng; điện thoại một cột, cuộn trang. */}
      <div className="grid grid-cols-1 gap-4 xl:min-h-0 xl:flex-1 xl:grid-cols-[minmax(0,1.35fr)_minmax(0,1fr)_minmax(0,0.8fr)] xl:grid-rows-[minmax(0,1fr)]">
        <div className="min-w-0 xl:min-h-0">
          <TodaySchedule rows={today} now={now} />
        </div>
        <div className="min-w-0 xl:min-h-0">
          <HomeTodo sessions={named} cut={cut} todayKey={todayKey} now={now} />
        </div>
        <div className="flex min-w-0 flex-col gap-4 xl:min-h-0">
          <div className="min-w-0 xl:min-h-0 xl:flex-1">
            <HomeNotices />
          </div>
          <div className="min-w-0 shrink-0">
            <QuickLinks />
          </div>
        </div>
      </div>
    </div>
  );
}

/** Biểu tượng trước chữ trong chip trạng thái (artifact S01: đồng hồ cho «Còn thiếu», «Chưa bắt đầu»; mặt trời cho «Sắp diễn ra»). */
const STATUS_ICON: Record<TodayStatus, IconName> = {
  xong: 'check',
  da_du: 'check',
  con_thieu: 'clock',
  khong_em: 'clock',
  dang: 'starting',
  sap: 'starting',
  chua: 'clock',
  khac: 'clock',
};

const STATUS_CLASS: Record<Exclude<TodayStatus, 'khac'>, string> = {
  xong: 'bg-success-subtle text-on-success-subtle',
  da_du: 'bg-success-subtle text-on-success-subtle',
  con_thieu: 'bg-warning-subtle text-on-warning-subtle',
  khong_em: 'bg-surface-subtle text-fg-label',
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
        // Lưới cột cố định (Chat 23:18): giờ | lớp + cơ sở·sĩ số | chip | nút; chip mọi dòng một cột thẳng hàng (lưới con dùng chung cột).
        // Danh sách cuộn riêng trong khối, đầu khối đứng yên.
        <ul className="flex min-h-0 flex-1 flex-col divide-y divide-border overflow-y-auto sm:grid sm:auto-rows-min sm:grid-cols-[auto_minmax(8rem,1fr)_auto_auto] sm:content-start">
          {rows.map((s) => {
            const status = todayStatus(s, now, focus);
            const students = s.progress?.attendance_total;
            const on = s.session_id === focus;
            return (
              <li
                key={s.session_id}
                className={cn(
                  'flex flex-wrap items-center gap-x-4 gap-y-2 border-l-[3px] py-3 pr-1 pl-3 sm:col-span-4 sm:grid sm:grid-cols-subgrid',
                  on ? 'border-brand-600 bg-brand-50' : 'border-border',
                )}
              >
                <span className="shrink-0 tabular whitespace-nowrap">
                  {hhmm(s.start_time)} – {hhmm(s.end_time)}
                </span>
                <span className="min-w-40 flex-1 sm:min-w-0">
                  {/* Tên lớp đọc được đủ: xuống tối đa hai dòng, rê chuột hiện mã lớp (Chat 20:21 17/12, lệch B: không cắt còn «Ti…»). */}
                  <span className="line-clamp-2 font-medium break-words" title={s.class_code}>
                    {s.class_name ?? s.subject_name ?? s.class_code}
                  </span>
                  <span className="block truncate text-caption text-fg-muted">
                    {[s.branch_name, students === undefined ? null : `${students} học sinh`]
                      .filter(Boolean)
                      .join(' · ')}
                  </span>
                </span>
                <span
                  className={cn(
                    'inline-flex items-center gap-1 justify-self-start rounded-full px-2.5 py-0.5 text-caption font-semibold whitespace-nowrap',
                    status === 'khac' ? 'bg-surface-subtle text-fg-label' : STATUS_CLASS[status],
                  )}
                >
                  <Icon name={STATUS_ICON[status]} size={16} />
                  {status === 'khac' ? (s.status_name ?? 'Nháp') : TODAY_STATUS_TEXT[status]}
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
    // Artifact S01 chỉ có hai ô; giữ ô này vì là lối vào duy nhất tới màn chấm bài (Chat 10:39 20/12).
    { to: '/gv/bai-can-cham', icon: 'todo', label: 'Bài tập cần chấm', tone: 'bg-warning-subtle' },
  ];
  return (
    <section aria-labelledby="gv-quick" className={HOME_CARD}>
      <HomeCardHead id="gv-quick" icon="bolt" title="Truy cập nhanh" />
      <ul className="grid flex-1 grid-cols-2 gap-3">
        {items.map((i): ReactNode => (
          <li key={i.to} className="flex">
            <Link
              to={i.to}
              className={cn(
                'focus-ring flex w-full flex-col items-center justify-center gap-1 rounded-box p-3 hover:shadow-1',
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
