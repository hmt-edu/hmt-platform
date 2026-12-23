// Trang chủ S01, khối «Công việc cần xử lý» (không có dòng quá hạn, R-V2-37). Máy chủ quyết buổi nào là của tôi (R-GV-08).
// Dòng đầu là nhắc «Hoàn tất buổi» (Gói 2): buổi đã điểm danh xong mà chưa có nội dung nên chưa tự Done (R-GIO-06).
import { useQuery } from '@tanstack/react-query';
import { Link } from 'react-router';
import { errorOf, rpc, useDb } from '../../lib/db';
import { Button, ButtonLink } from '../../ui/Button';
import { Alert, Spinner, StateView } from '../../ui/Feedback';
import { cn } from '../../ui/cn';
import { Icon, type IconName } from '../../ui/icons';
import { DEBT_PATH, TESTS_PATH } from '../../nav/teacherNav';
import {
  contentReminder,
  needsContent,
  todoLeftover,
  todoRows,
  todoSummary,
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
        !cut && (
          <div className="flex flex-1 items-center justify-center">
            <TodoEmpty todayKey={todayKey} sessions={sessions} now={now} />
          </div>
        )
      ) : (
        // Dòng xếp từ trên xuống, mỗi dòng có vạch dưới như artifact S01. Thẻ cao theo thẻ bên cạnh thì dòng giãn VỪA PHẢI
        // (tối đa 4,5rem một dòng), không dàn đều ra cả thẻ (anh Trường 15/12: hai dòng cách nhau cả mảng trống).
        // Trang chủ một màn (Chat 23:18): danh sách cuộn riêng trong khối, đầu khối và «Xem tất cả» đứng yên.
        <ul className="flex min-h-0 flex-1 flex-col overflow-y-auto [&>li]:flex [&>li]:max-h-18 [&>li]:flex-1 [&>li]:border-b [&>li]:border-border [&>li>a]:w-full">
          {reminder && (
            <li>
              <TodoLink
                to={reminder.to}
                title="Buổi chưa có nội dung"
                hint={reminder.text}
                look={TODO_LOOK.content}
                count={sessions.filter((s) => needsContent(s, now)).length}
              />
            </li>
          )}
          {rows.map((r) => (
            <li key={r.key}>
              <TodoLink
                to={r.to}
                title={r.title}
                hint={todoSummary(r)}
                count={r.count}
                look={TODO_LOOK[r.key]}
              />
            </li>
          ))}
          {pending > 0 && (
            <li>
              <TodoLink
                // Một phiếu thì mở thẳng màn chấm.
                to={
                  pending === 1 && tests.data?.rows[0]
                    ? `/gv/phieu-test/${tests.data.rows[0].test_id}`
                    : TESTS_PATH
                }
                title="Phiếu kiểm tra đầu vào chờ chấm"
                count={pending}
                look={TODO_LOOK.tests}
              />
            </li>
          )}
        </ul>
      )}
    </section>
  );
}

/** Biểu tượng và màu từng loại việc (artifact S01): BTVN bút cam, nhận xét xanh dương, phiếu kiểm tra xanh lá; loại khác như BTVN. */
type TodoLook = { icon: IconName; tile: string; chip: string };
const DEFAULT_LOOK: TodoLook = {
  icon: 'edit',
  tile: 'bg-brand-50 text-brand-700',
  chip: 'bg-warning-subtle text-on-warning-subtle',
};
const TODO_LOOK: Record<string, TodoLook> = {
  homework: DEFAULT_LOOK,
  review: {
    icon: 'results',
    tile: 'bg-info-subtle text-info',
    chip: 'bg-info-subtle text-on-info-subtle',
  },
  tests: {
    icon: 'file',
    tile: 'bg-success-subtle text-success',
    chip: 'bg-success-subtle text-on-success-subtle',
  },
  content: {
    icon: 'calendar',
    tile: 'bg-info-subtle text-info',
    chip: 'bg-info-subtle text-on-info-subtle',
  },
};

function TodoLink({
  to,
  title,
  hint,
  count,
  look = DEFAULT_LOOK,
}: {
  to: string;
  title: string;
  look?: TodoLook | undefined;
  /** Buổi nào: hiện khi rê chuột (canvas S01 mỗi dòng chỉ tên việc và số). */
  hint?: string | undefined;
  count: number;
}) {
  return (
    <Link
      to={to}
      title={hint}
      className="focus-ring tap flex items-center justify-between gap-3 py-3 hover:bg-hover"
    >
      <span
        className={cn('flex size-9 shrink-0 items-center justify-center rounded-box', look.tile)}
      >
        <Icon name={look.icon} size={16} />
      </span>
      <span className="min-w-0 flex-1">{title}</span>
      <span className={cn('shrink-0 rounded-full px-2.5 font-semibold tabular', look.chip)}>
        {count}
      </span>
    </Link>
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
