// GV2-05 Chi tiết lớp, tab «Yêu cầu» (ảnh điện thoại GV2-05_dt_tab_yeu_cau): yêu cầu gắn với lớp này và nút Tạo yêu cầu điền sẵn lớp.
// Máy chủ quyết quyền, cờ phân hệ và phạm vi (app.teacher_class_tickets, R-CS-10): chỉ yêu cầu do chính giáo viên tạo (anh chốt 14/12, mig 848).
// Danh sách chưa có ngày cập nhật nên hiện ngày tạo.
import { GvStatusChip } from '../../ui/GvStatusChip';
import { ticketStatusTone } from '../../ui/gvStatusTone';
import { Link } from 'react-router';
import { errorOf } from '../../lib/db';
import { formatDate } from '../../lib/format';
import { Button, ButtonLink } from '../../ui/Button';
import { Alert, Spinner, StateView } from '../../ui/Feedback';
import { statusName } from './ticketLogic';
import { useClassTickets } from './useClassTickets';

export function ClassRequestsTab({
  classId,
  onShowAll,
}: {
  classId: string;
  /** Ở Tổng quan: chỉ yêu cầu ĐANG MỞ (máy chủ lọc), có nút «Xem tất cả» sang tab «Yêu cầu» (A4). */
  onShowAll?: () => void;
}) {
  const query = useClassTickets(classId, onShowAll ? 'DANG_MO' : undefined);
  const create = (
    <ButtonLink
      to={`/gv/ho-tro/tao?class_id=${classId}&tu=lop`}
      icon="plus"
      className="max-sm:w-full max-sm:justify-center"
    >
      Tạo yêu cầu
    </ButtonLink>
  );
  return (
    <section
      aria-labelledby="gv11-yc"
      className={
        onShowAll
          ? 'flex flex-1 flex-col gap-2 rounded-control border border-border bg-surface p-3'
          : 'flex max-w-xl flex-col gap-2'
      }
    >
      <h2 id="gv11-yc" className="text-h4">
        Yêu cầu của lớp
      </h2>
      {query.isPending ? (
        <Spinner />
      ) : query.isError ? (
        errorOf(query.error).code === 'HMT_TINH_NANG_TAT' ? (
          <StateView kind="forbidden" title="Phân hệ chưa bật" headingLevel={2}>
            {errorOf(query.error).message}
          </StateView>
        ) : (
          <div className="flex flex-col gap-2">
            <Alert tone="danger">{errorOf(query.error).message}</Alert>
            <div>
              <Button onClick={() => void query.refetch()}>Thử lại</Button>
            </div>
          </div>
        )
      ) : (
        <>
          {query.data.rows.length === 0 ? (
            <p className="text-body text-fg-muted">
              {onShowAll ? 'Lớp không có yêu cầu đang mở.' : 'Lớp chưa có yêu cầu nào.'}
            </p>
          ) : (
            <ul className="flex flex-col gap-2">
              {query.data.rows.map((r) => (
                <li
                  key={r.id}
                  className="flex flex-col gap-1 rounded-control border border-border bg-surface p-3"
                >
                  {r.can_open ? (
                    <Link
                      to={`/gv/ho-tro/${r.id}`}
                      className="focus-ring tap font-semibold text-fg underline-offset-2 hover:underline"
                    >
                      {r.title}
                    </Link>
                  ) : (
                    <p className="font-semibold">{r.title}</p>
                  )}
                  <p className="flex flex-wrap items-center gap-2 text-caption text-fg-muted">
                    <GvStatusChip tone={ticketStatusTone(r.status_code)}>
                      {statusName(r.status_code)}
                    </GvStatusChip>
                    {r.code} · Tạo {formatDate(r.created_at)}
                  </p>
                </li>
              ))}
            </ul>
          )}
          {query.data.total > query.data.rows.length && (
            <p className="text-caption text-fg-muted">
              Hiện {query.data.rows.length} trên {query.data.total} yêu cầu. Xem đủ ở{' '}
              <Link to="/gv/ho-tro" className="text-link underline">
                Hỗ trợ
              </Link>
              .
            </p>
          )}
          <div className="flex flex-wrap gap-2">
            {create}
            {onShowAll && <Button onClick={onShowAll}>Xem tất cả yêu cầu</Button>}
          </div>
        </>
      )}
    </section>
  );
}
