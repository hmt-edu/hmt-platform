// GV2-05 Chi tiết lớp, tab «Yêu cầu» (khung GV2-05_dt_tab_yeu_cau, canvas v10): «Yêu cầu của lớp» và nút «Tạo yêu cầu» điền sẵn lớp.
// Dùng lại app.teacher_class_tickets (migration 764, lọc p_class_id; máy chủ chỉ trả yêu cầu giáo viên xem được, R-GV-25).
// Vênh khung có chủ đích: khung ghi «Cập nhật dd/mm», hàm chưa trả giờ cập nhật nên hiện «Tạo dd/mm».
import { useQuery } from '@tanstack/react-query';
import { Link } from 'react-router';
import { errorOf, rpc, useDb } from '../../lib/db';
import { formatDayMonth } from '../../lib/format';
import { Button, ButtonLink } from '../../ui/Button';
import { Tag } from '../../ui/Data';
import { Alert, Spinner } from '../../ui/Feedback';
import { statusName, type TicketPage } from './ticketLogic';

const PAGE_LIMIT = 50; // allow-number: số dòng mặc định một trang (luật Hiệu năng: mặc định 50)

function statusTone(code: string): 'success' | 'info' | 'neutral' {
  if (code === 'DA_XU_LY') return 'success';
  if (code === 'DA_DONG' || code === 'DA_HUY') return 'neutral';
  return 'info';
}

export function ClassTicketsTab({ classId }: { classId: string }) {
  const supabase = useDb();
  const query = useQuery({
    queryKey: ['gv-tickets', 'class', classId],
    queryFn: () =>
      rpc<TicketPage>(supabase, 'teacher_class_tickets', {
        p_limit: PAGE_LIMIT,
        p_offset: 0,
        p_class_id: classId,
        p_filter: null,
      }),
  });
  const rows = query.data?.rows ?? [];
  const total = query.data?.total ?? 0;
  return (
    <section aria-labelledby="gv-class-tickets" className="flex flex-col gap-3">
      <h2 id="gv-class-tickets" className="text-h4">
        Yêu cầu của lớp
      </h2>
      {query.isPending && <Spinner />}
      {query.isError && (
        <div className="flex flex-col items-start gap-2">
          <Alert tone="danger">{errorOf(query.error).message}</Alert>
          <Button onClick={() => void query.refetch()}>Thử lại</Button>
        </div>
      )}
      {query.data && rows.length === 0 && (
        <p className="text-body text-fg-muted">Lớp chưa có yêu cầu nào.</p>
      )}
      {rows.length > 0 && (
        <ul className="flex flex-col gap-2">
          {rows.map((r) => (
            <li key={r.id}>
              <Link
                to={`/gv/ho-tro/${r.id}`}
                className="tap flex flex-col items-start gap-1 rounded-control border border-border bg-surface p-3 hover:bg-surface-subtle"
              >
                <span className="font-semibold">{r.title}</span>
                <span className="flex flex-wrap items-center gap-2">
                  <Tag tone={statusTone(r.status_code)}>{statusName(r.status_code)}</Tag>
                  <span className="text-caption text-fg-muted">
                    Tạo {formatDayMonth(r.created_at)}
                  </span>
                </span>
              </Link>
            </li>
          ))}
        </ul>
      )}
      {total > rows.length && (
        <p className="text-caption text-fg-muted">
          Hiện {rows.length}/{total} yêu cầu mới nhất.
        </p>
      )}
      <ButtonLink
        to={`/gv/ho-tro/tao?class_id=${classId}&tu=lop`}
        icon="plus"
        className="max-sm:min-h-target"
      >
        Tạo yêu cầu
      </ButtonLink>
    </section>
  );
}
