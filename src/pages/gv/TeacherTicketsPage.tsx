// GV2-06 Hỗ trợ · Bảng ticket (cổng giáo viên, thay GV-14; R-CS-10): ticket trong các lớp mình được phân công và ticket mình tạo, mọi loại. Giáo viên không
// duyệt, không đổi trạng thái; cơ sở xử lý. Máy chủ quyết quyền, cờ AFTERSALE và phạm vi (app.teacher_class_tickets), phân trang ở máy chủ.
// Ghi chú nội bộ (R-GV-25) không có trong dữ liệu danh sách. Chưa làm theo khung (cần hàm DB, PR sau): Kanban, chip lọc trạng thái, cột Tính chất,
// Buổi trong cột «Lớp, buổi, học sinh», trang chi tiết với Trao đổi và «Xác nhận đã ổn».
import { useQuery } from '@tanstack/react-query';
import { useState } from 'react';
import { errorOf, rpc, toHmtError, useDb } from '../../lib/db';
import { Button, ButtonLink } from '../../ui/Button';
import { Tag } from '../../ui/Data';
import { Alert, Spinner, StateView } from '../../ui/Feedback';
import { formatDateTime } from '../../lib/format';
import { categoryPath, scopeText, statusName, type TicketPage } from './ticketLogic';
import { GvForbidden } from './GvForbidden';
import { isForbidden } from './forbidden';

const MUTED = <span className="text-fg-muted">—</span>;
const PAGE_SIZE = 20; // allow-number: số dòng một trang trên điện thoại (máy chủ giới hạn tối đa theo cài đặt)

export function TeacherTicketsPage() {
  const supabase = useDb();
  const [page, setPage] = useState(0);
  const query = useQuery({
    queryKey: ['gv-tickets', page],
    retry: false,
    queryFn: () =>
      rpc<TicketPage>(supabase, 'teacher_class_tickets', {
        p_limit: PAGE_SIZE,
        p_offset: page * PAGE_SIZE,
      }),
  });
  // Tên mức độ lấy từ danh mục Mức độ ticket (Khẩn, Cao, Thường, Thấp; R-V2-26), không viết cứng.
  const priorities = useQuery({
    queryKey: ['gv-ticket-priorities'],
    staleTime: Infinity,
    queryFn: async (): Promise<Map<string, string>> => {
      const { data, error } = await supabase
        .schema('app')
        .from('catalog_item')
        .select('code, name')
        .eq('catalog_code', 'TICKET_PRIORITY');
      if (error) throw toHmtError(error);
      const rows = (data ?? []) as { code: string; name: string }[];
      return new Map(rows.map((c) => [c.code, c.name]));
    },
  });
  const priorityName = (code: string) => priorities.data?.get(code) ?? code;
  return (
    <div className="mx-auto flex max-w-6xl flex-col gap-4 p-3">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <h1 className="text-h2">Hỗ trợ</h1>
        <ButtonLink to="/gv/ho-tro/tao" variant="primary">
          Tạo yêu cầu
        </ButtonLink>
      </div>
      <p className="text-body text-fg-muted">
        Thầy cô thấy yêu cầu mình tạo và yêu cầu gắn với lớp của mình. Ghi chú nội bộ của người xử
        lý không hiển thị.
      </p>
      {query.isPending ? (
        <Spinner />
      ) : query.isError ? (
        errorOf(query.error).code === 'HMT_TINH_NANG_TAT' ? (
          <StateView kind="forbidden" title="Phân hệ chưa bật" headingLevel={2}>
            {errorOf(query.error).message}
          </StateView>
        ) : isForbidden(query.error) ? (
          <GvForbidden />
        ) : (
          <div className="flex flex-col gap-2">
            <Alert tone="danger">{errorOf(query.error).message}</Alert>
            <div>
              <Button onClick={() => void query.refetch()}>Thử lại</Button>
            </div>
          </div>
        )
      ) : query.data.rows.length === 0 ? (
        <StateView kind="empty" title="Chưa có yêu cầu nào" headingLevel={2}>
          Yêu cầu thầy cô tạo và yêu cầu gắn với lớp thầy cô dạy sẽ hiện ở đây.
        </StateView>
      ) : (
        <>
          <p className="text-caption text-fg-muted">{query.data.total} yêu cầu</p>
          <div className="overflow-x-auto rounded-control border border-border">
            <table aria-label="Yêu cầu hỗ trợ" className="w-full text-body">
              <thead className="bg-surface-subtle text-left text-caption text-fg-muted">
                <tr>
                  <th className="px-3 py-2">Mã</th>
                  <th className="px-3 py-2">Yêu cầu</th>
                  <th className="px-3 py-2">Mức độ</th>
                  <th className="px-3 py-2">Lớp, học sinh</th>
                  <th className="px-3 py-2">Trạng thái</th>
                  <th className="px-3 py-2">Hạn xử lý</th>
                  <th className="px-3 py-2">Người phụ trách</th>
                </tr>
              </thead>
              <tbody>
                {query.data.rows.map((r) => (
                  <tr key={r.id} className="border-t border-border align-top">
                    <td className="px-3 py-2 font-semibold whitespace-nowrap">{r.code}</td>
                    <td className="px-3 py-2">
                      <p>{r.title}</p>
                      {categoryPath(r) && (
                        <p className="text-caption text-fg-muted">{categoryPath(r)}</p>
                      )}
                    </td>
                    <td className="px-3 py-2">
                      {r.priority_code === 'KHAN' ? (
                        <Tag tone="danger">{priorityName(r.priority_code)}</Tag>
                      ) : (
                        priorityName(r.priority_code)
                      )}
                    </td>
                    <td className="px-3 py-2">{scopeText(r) ?? MUTED}</td>
                    <td className="px-3 py-2">
                      <Tag tone="neutral">{statusName(r.status_code)}</Tag>
                    </td>
                    <td className="px-3 py-2 whitespace-nowrap">
                      <p>{r.resolve_due_at ? formatDateTime(r.resolve_due_at) : MUTED}</p>
                      {r.sla_state === 'QUA_HAN' && <Tag tone="danger">Quá hạn</Tag>}
                      {r.sla_state === 'SAP_QUA_HAN' && <Tag tone="warning">Sắp quá hạn</Tag>}
                    </td>
                    <td className="px-3 py-2">{r.assignee_name ?? MUTED}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
          <p className="text-caption text-fg-muted">
            Hạn xử lý theo nhóm con. Gần hết hạn thì hiện «Sắp quá hạn», quá hạn thì hiện «Quá hạn».
            Bảy trạng thái: Mới, Đã giao, Đang xử lý, Chờ thông tin, Đã xử lý, Đã đóng, Đã huỷ.
          </p>
        </>
      )}
      {query.data && query.data.total > PAGE_SIZE && (
        <div className="flex items-center gap-2">
          <Button disabled={page === 0} onClick={() => setPage(page - 1)}>
            Trang trước
          </Button>
          <span className="text-caption text-fg-muted">
            {page * PAGE_SIZE + 1}–{Math.min((page + 1) * PAGE_SIZE, query.data.total)} /{' '}
            {query.data.total}
          </span>
          <Button
            disabled={(page + 1) * PAGE_SIZE >= query.data.total}
            onClick={() => setPage(page + 1)}
          >
            Trang sau
          </Button>
        </div>
      )}
    </div>
  );
}
