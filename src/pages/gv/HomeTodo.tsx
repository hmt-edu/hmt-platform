// GV2-04 Trang chủ, khối «Việc cần làm» (không có dòng quá hạn, R-V2-37). Máy chủ quyết buổi nào là của tôi (R-GV-08).
// Dòng đầu là nhắc «Hoàn tất buổi» (Gói 2): buổi đã điểm danh xong mà chưa có nội dung nên chưa tự Done (R-GIO-06).
import { useQuery } from '@tanstack/react-query';
import { Link } from 'react-router';
import { errorOf, rpc, useDb } from '../../lib/db';
import { Button, ButtonLink } from '../../ui/Button';
import { Alert, Spinner, StateView } from '../../ui/Feedback';
import { Icon } from '../../ui/icons';
import {
  contentReminder,
  todoLeftover,
  todoRows,
  todoSummary,
  type ContentReminder,
} from './homeTodoLogic';
import { addDays, type MySession, type MySessionsResult } from './todayLogic';
import { withClassNames, type MyClass } from './classesLogic';

const ROW_LIMIT = 100; // allow-number: trần số dòng một lần gọi của máy chủ
/** Xét hai tuần gần nhất: đủ cho việc chưa quá hạn, BTVN treo và báo cáo lớp còn thiếu (giới hạn hiển thị, không phải luật). */
const BACK_DAYS = 13; // allow-number: 14 ngày tính cả hôm nay

export function HomeTodo({
  todayKey,
  now,
  classes,
}: {
  todayKey: string;
  now: Date;
  /** Danh sách lớp của tôi để ghi tên lớp ngắn (A1); chưa có thì dùng tên cũ. */
  classes?: MyClass[] | undefined;
}) {
  const supabase = useDb();
  const query = useQuery({
    queryKey: ['gv-home-todo', todayKey],
    queryFn: () =>
      rpc<MySessionsResult>(supabase, 'teacher_my_sessions', {
        p_mode: 'NGAY',
        p_from: addDays(todayKey, -BACK_DAYS),
        p_to: todayKey,
        p_limit: ROW_LIMIT,
      }),
    refetchOnWindowFocus: true,
  });
  const sessions = query.data ? withClassNames(query.data.rows, classes) : [];
  const rows = query.data ? todoRows(sessions, now) : [];
  const cut = query.data !== undefined && query.data.total > query.data.rows.length;
  // Nhắc nhập nội dung buổi là dòng ĐẦU của «Việc cần làm» (khung GV2-04, B3: sắp hạn hoàn tất nên xếp đầu), không còn banner riêng.
  const reminder = query.data ? contentReminder(sessions, now, todayKey) : null;
  return (
    <>
      <section aria-labelledby="gv-todo" className="flex flex-col gap-2">
        <h2 id="gv-todo" className="text-h3">
          Việc cần làm
        </h2>
        {query.isPending ? (
          <Spinner />
        ) : query.isError ? (
          <>
            <Alert tone="danger">{errorOf(query.error).message}</Alert>
            <div>
              <Button onClick={() => void query.refetch()}>Thử lại</Button>
            </div>
          </>
        ) : (
          <>
            {cut && (
              <Alert tone="warning">Có nhiều buổi quá, chỉ xét một phần. Xem đủ ở Lịch dạy.</Alert>
            )}
            {rows.length === 0 && !reminder ? (
              !cut && <TodoEmpty todayKey={todayKey} sessions={query.data.rows} now={now} />
            ) : (
              <ul className="divide-y divide-border rounded-control border border-border bg-surface">
                {reminder && (
                  <li>
                    <ContentReminderRow reminder={reminder} />
                  </li>
                )}
                {rows.map((r) => (
                  <li key={r.key}>
                    <Link
                      to={r.to}
                      className="tap flex items-center justify-between gap-3 p-3 hover:bg-surface-subtle"
                    >
                      {/* Khung GV2-04: biểu tượng tròn đầu dòng, số dạng viên, mũi tên cuối dòng. */}
                      <span className="flex size-8 shrink-0 items-center justify-center rounded-full bg-warning-subtle text-on-warning-subtle">
                        <Icon name="warning" size={16} />
                      </span>
                      <span className="min-w-0 flex-1">
                        <span className="block font-semibold">{r.title}</span>
                        <span className="block text-caption text-fg-muted">{todoSummary(r)}</span>
                      </span>
                      <span className="shrink-0 rounded-full bg-warning-subtle px-2.5 font-semibold tabular text-on-warning-subtle">
                        {r.count}
                      </span>
                      <span className="shrink-0 text-fg-muted">
                        <Icon name="chevronRight" size={16} />
                      </span>
                    </Link>
                  </li>
                ))}
              </ul>
            )}
          </>
        )}
      </section>
    </>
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
