// GV2-04 Trang chủ, khối «Yêu cầu của tôi». Dùng lại app.teacher_class_tickets (migration 750); khối phụ: không chắn phần buổi dạy
// khi tải lỗi (xem HomeBlockError); phân hệ Hỗ trợ tắt thì ẩn.
import { useQuery } from '@tanstack/react-query';
import { Link } from 'react-router';
import { rpc, useDb } from '../../lib/db';
import { ButtonLink } from '../../ui/Button';
import { Tag } from '../../ui/Data';
import { HomeBlockError } from './HomeBlockError';
import { myOpenTickets } from './homeLogic';
import { statusName, type TicketPage } from './ticketLogic';

const SCAN_LIMIT = 100; // allow-number: số yêu cầu mới nhất xét để lọc ra của mình (trần một trang của máy chủ)

export function HomeMyTickets() {
  const supabase = useDb();
  const query = useQuery({
    queryKey: ['gv-tickets', 'home'],
    retry: false,
    queryFn: () =>
      rpc<TicketPage>(supabase, 'teacher_class_tickets', {
        p_limit: SCAN_LIMIT,
        p_offset: 0,
        p_filter: null,
      }),
  });
  if (query.isError)
    return (
      <HomeBlockError
        title="Yêu cầu của tôi"
        error={query.error}
        onRetry={() => void query.refetch()}
      />
    );
  if (!query.data) return null;
  const rows = myOpenTickets(query.data.rows);
  if (rows.length === 0) return null;
  return (
    <section aria-labelledby="gv-my-tickets" className="flex flex-col gap-2">
      <h2 id="gv-my-tickets" className="text-h3">
        Yêu cầu của tôi
      </h2>
      <ul className="divide-y divide-border rounded-control border border-border bg-surface">
        {rows.map((r) => (
          <li key={r.id}>
            <Link
              to={`/gv/ho-tro/${r.id}`}
              className="tap flex flex-col items-start gap-1 p-3 hover:bg-surface-subtle"
            >
              <span className="font-semibold">{r.title}</span>
              <Tag tone={r.status_code === 'DA_XU_LY' ? 'success' : 'info'}>
                {r.status_code === 'DA_XU_LY'
                  ? 'Đã xử lý, chờ xác nhận'
                  : statusName(r.status_code)}
              </Tag>
            </Link>
          </li>
        ))}
      </ul>
      <ButtonLink to="/gv/ho-tro/tao" className="max-sm:min-h-target">
        Tạo yêu cầu
      </ButtonLink>
    </section>
  );
}
