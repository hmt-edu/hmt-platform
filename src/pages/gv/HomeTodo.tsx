// Trang chủ S01, khối «Công việc cần xử lý» (không có dòng quá hạn, R-V2-37). Máy chủ quyết buổi nào là của tôi (R-GV-08).
// Dòng đầu là nhắc «Hoàn tất buổi» (Gói 2): buổi đã điểm danh xong mà chưa có nội dung nên chưa tự Done (R-GIO-06).
import { useQuery } from '@tanstack/react-query';
import { Link } from 'react-router';
import { errorOf, rpc, useDb } from '../../lib/db';
import { Button, ButtonLink } from '../../ui/Button';
import { Alert, Spinner, StateView } from '../../ui/Feedback';
import { Icon } from '../../ui/icons';
import { DEBT_PATH } from '../../nav/teacherNav';
import {
  contentReminder,
  todoLeftover,
  todoRows,
  todoSummary,
  type ContentReminder,
} from './homeTodoLogic';
import type { MySession, MySessionsResult } from './todayLogic';
import type { PendingTestsResult } from './testGrading';
import { HOME_CARD, HomeCardHead } from './HomeCard';

const ROW_LIMIT = 100; // allow-number: trần số dòng một lần gọi của máy chủ

export function HomeTodo({
  sessions,
  cut,
  todayKey,
  now,
}: {
  /** Buổi 14 ngày gần nhất của tôi (Trang chủ tải một lần, đã gắn tên lớp). */
  sessions: MySession[];
  cut: boolean;
  todayKey: string;
  now: Date;
}) {
  const supabase = useDb();
  const tests = useQuery({
    queryKey: ['gv-todo-count-tests'],
    retry: false,
    queryFn: () => rpc<PendingTestsResult>(supabase, 'teacher_my_pending_tests', { p_limit: 1 }),
  });
  const rows = todoRows(sessions, now);
  const pending = tests.data?.total ?? 0;
  // Nhắc nhập nội dung buổi là dòng ĐẦU (B3: sắp hạn hoàn tất nên xếp đầu), không có banner riêng.
  const reminder = contentReminder(sessions, now, todayKey);
  const count = rows.length + (reminder ? 1 : 0) + (pending > 0 ? 1 : 0);
  return (
    <section aria-labelledby="gv-todo" className={HOME_CARD}>
      <HomeCardHead
        id="gv-todo"
        icon="todo"
        title="Công việc cần xử lý"
        count={count}
        link={{ to: DEBT_PATH, text: 'Xem tất cả' }}
      />
      {cut && <Alert tone="warning">Có nhiều buổi quá, chỉ xét một phần. Xem đủ ở Lịch dạy.</Alert>}
      {count === 0 ? (
        !cut && <TodoEmpty todayKey={todayKey} sessions={sessions} now={now} />
      ) : (
        <ul className="divide-y divide-border">
          {reminder && (
            <li>
              <ContentReminderRow reminder={reminder} />
            </li>
          )}
          {rows.map((r) => (
            <li key={r.key}>
              <TodoLink to={r.to} title={r.title} note={todoSummary(r)} count={r.count} />
            </li>
          ))}
          {pending > 0 && (
            <li>
              <TodoLink
                to={DEBT_PATH}
                title="Phiếu kiểm tra đầu vào chờ chấm"
                note=""
                count={pending}
              />
            </li>
          )}
        </ul>
      )}
    </section>
  );
}

function TodoLink({
  to,
  title,
  note,
  count,
}: {
  to: string;
  title: string;
  note: string;
  count: number;
}) {
  return (
    <Link to={to} className="tap flex items-center justify-between gap-3 py-3 hover:bg-hover">
      <span className="flex size-9 shrink-0 items-center justify-center rounded-box bg-brand-50 text-brand-700">
        <Icon name="edit" size={16} />
      </span>
      <span className="min-w-0 flex-1">
        <span className="block font-semibold">{title}</span>
        {note && <span className="block text-caption text-fg-muted">{note}</span>}
      </span>
      <span className="shrink-0 rounded-full bg-warning-subtle px-2.5 font-semibold tabular text-on-warning-subtle">
        {count}
      </span>
    </Link>
  );
}

/** Dòng nhắc nhập nội dung buổi (đầu «Việc cần làm»), nút hành động ngay trên dòng; hết thiếu thì tự ẩn. */
function ContentReminderRow({ reminder }: { reminder: ContentReminder }) {
  return (
    <div className="flex flex-wrap items-center gap-3 bg-warning-subtle/40 p-3">
      <span className="flex size-8 shrink-0 items-center justify-center rounded-full bg-warning-subtle text-on-warning-subtle">
        <Icon name="warning" size={16} />
      </span>
      <span className="min-w-0 flex-1">
        {reminder.title && <span className="block font-semibold">{reminder.title}</span>}
        <span
          className={reminder.title ? 'block text-caption text-fg-muted' : 'block font-semibold'}
        >
          {reminder.text}
        </span>
      </span>
      <ButtonLink to={reminder.to} size="sm">
        {reminder.action}
      </ButtonLink>
    </div>
  );
}

/** Không còn dòng nào: hỏi thêm các buổi còn nợ rồi mới được ghi «Đã xong hết việc» (buổi quá hạn không thành dòng). */
function TodoEmpty({
  todayKey,
  sessions,
  now,
}: {
  todayKey: string;
  sessions: MySession[];
  now: Date;
}) {
  const supabase = useDb();
  const owed = useQuery({
    queryKey: ['gv-home-todo-owed', todayKey],
    queryFn: () =>
      rpc<MySessionsResult>(supabase, 'teacher_my_sessions', {
        p_mode: 'CAN_LAM',
        p_limit: ROW_LIMIT,
      }),
    refetchOnWindowFocus: true,
  });
  if (owed.isPending) return <Spinner />;
  if (owed.isError) {
    return (
      <>
        <Alert tone="danger">{errorOf(owed.error).message}</Alert>
        <div>
          <Button onClick={() => void owed.refetch()}>Thử lại</Button>
        </div>
      </>
    );
  }
  const left = todoLeftover(sessions, owed.data, now);
  return left ? (
    <StateView
      kind="empty"
      title={left.title}
      headingLevel={2}
      actions={<ButtonLink to={left.to}>Xem buổi còn việc</ButtonLink>}
    >
      {left.text}
    </StateView>
  ) : (
    <StateView kind="empty" title="Đã xong hết việc" headingLevel={2}>
      Không còn điểm danh, nhận xét, BTVN hay báo cáo lớp nào đang chờ.
    </StateView>
  );
}
