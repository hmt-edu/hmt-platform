// GV2-04 Trang chủ, khối «Việc cần làm» (không có dòng quá hạn, R-V2-37). Máy chủ quyết buổi nào là của tôi (R-GV-08).
import { useQuery } from '@tanstack/react-query';
import { Link } from 'react-router';
import { errorOf, rpc, useDb } from '../../lib/db';
import { Button } from '../../ui/Button';
import { Alert, Spinner, StateView } from '../../ui/Feedback';
import { todoRows } from './homeTodoLogic';
import { addDays, type MySessionsResult } from './todayLogic';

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
            !cut && (
              <StateView kind="empty" title="Đã xong hết việc" headingLevel={2}>
                Không còn điểm danh, nhận xét, BTVN hay báo cáo lớp nào đang chờ.
              </StateView>
            )
          ) : (
            <ul className="divide-y divide-border rounded-control border border-border bg-surface">
              {rows.map((r) => (
                <li key={r.key}>
                  <Link
                    to={r.to}
                    className="tap flex items-start justify-between gap-3 p-3 hover:bg-surface-subtle"
                  >
                    <span className="min-w-0">
                      <span className="block font-semibold">{r.title}</span>
                      <span className="block text-caption text-fg-muted">
                        {r.parts.join(' · ')}
                      </span>
                    </span>
                    <span className="shrink-0 font-semibold tabular">{r.count}</span>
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
