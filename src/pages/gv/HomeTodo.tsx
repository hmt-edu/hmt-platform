// GV2-04 Trang chủ, khối «Việc cần làm» (không có dòng quá hạn, R-V2-37). Máy chủ quyết buổi nào là của tôi (R-GV-08).
import { useQuery } from '@tanstack/react-query';
import { Link } from 'react-router';
import { errorOf, rpc, useDb } from '../../lib/db';
import { Button, ButtonLink } from '../../ui/Button';
import { Alert, Spinner, StateView } from '../../ui/Feedback';
import { Icon } from '../../ui/icons';
import { todoLeftover, todoRows } from './homeTodoLogic';
import { addDays, type MySession, type MySessionsResult } from './todayLogic';

const ROW_LIMIT = 100; // allow-number: trần số dòng một lần gọi của máy chủ
/** Xét hai tuần gần nhất: đủ cho việc chưa quá hạn, BTVN treo và báo cáo lớp còn thiếu (giới hạn hiển thị, không phải luật). */
const BACK_DAYS = 13; // allow-number: 14 ngày tính cả hôm nay

export function HomeTodo({ todayKey, now }: { todayKey: string; now: Date }) {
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
  const rows = query.data ? todoRows(query.data.rows, now) : [];
  const cut = query.data !== undefined && query.data.total > query.data.rows.length;
  return (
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
          {rows.length === 0 ? (
            !cut && <TodoEmpty todayKey={todayKey} sessions={query.data.rows} now={now} />
          ) : (
            <ul className="divide-y divide-border rounded-control border border-border bg-surface">
              {rows.map((r) => (
                <li key={r.key}>
                  <Link
                    to={r.to}
                    className="tap flex items-start justify-between gap-3 p-3 hover:bg-surface-subtle max-sm:items-center"
                  >
                    {/* Khung điện thoại GV2-04: biểu tượng tròn đầu dòng, số dạng viên, mũi tên cuối dòng. */}
                    <span className="flex size-8 shrink-0 items-center justify-center rounded-full bg-warning-subtle text-on-warning-subtle sm:hidden">
                      <Icon name="warning" size={16} />
                    </span>
                    <span className="min-w-0 flex-1">
                      <span className="block font-semibold">{r.title}</span>
                      <span className="block text-caption text-fg-muted">
                        {r.parts.join(' · ')}
                      </span>
                    </span>
                    <span className="shrink-0 font-semibold tabular max-sm:rounded-full max-sm:bg-warning-subtle max-sm:px-2.5 max-sm:text-on-warning-subtle">
                      {r.count}
                    </span>
                    <span className="shrink-0 text-fg-muted sm:hidden">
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
