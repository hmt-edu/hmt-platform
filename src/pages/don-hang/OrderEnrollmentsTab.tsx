// Tab «Ghi danh» của bản ghi Đơn hàng (khung BH05_thu, canvas 9933): bảng các ghi danh đơn đã sinh, cột Ghi danh, Học sinh,
// Lớp, Giờ cấp, Tình trạng; bấm dòng mở hồ sơ ghi danh. Tester 10:16 28/12: tab trước chỉ có câu giải thích.
// Đọc bằng enrollment_list lọc order_id (một lần gọi, phân trang máy chủ); quyền theo Ghi danh · Xem như nút số đếm bên trên.
import { Link } from 'react-router';
import { errorOf, useIntSetting } from '../../lib/db';
import { formatMoney } from '../../lib/format';
import { Table, Tag } from '../../ui/Data';
import { Alert } from '../../ui/Feedback';
import type { EnrollmentRow } from '../ghi-danh/enrollTypes';
import { statusTone } from '../ghi-danh/enrollConfig';
import { hourMinutesTitle, hourText } from '../ghi-danh/hourMinutes';
import { useEnrollmentPage } from '../ghi-danh/useEnrollmentData';

type Props = {
  orderId: string;
  /** Người xem có Ghi danh · Xem. */
  canView: boolean;
  depositMin: number | null;
  open: (path: string) => void;
};

export function OrderEnrollmentsTab({ orderId, canView, depositMin, open }: Props) {
  const maxPage = useIntSetting('list_page_size_max');
  const page = useEnrollmentPage({ order_id: orderId }, 'code_asc', 0, maxPage, canView);
  const rule = (
    <>
      Ghi danh sinh khi tiền đã vào đủ cọc tối thiểu
      {depositMin !== null ? ` ${formatMoney(depositMin)}` : ''} (mỗi dòng đơn một ghi danh).
    </>
  );
  if (!canView)
    return (
      <p className="text-fg-muted">
        {rule} Xem ở màn {/* duong-dan-menu: màn Ghi danh chung, không phải trang con */}
        <Link to="/crm/ghi-danh" className="text-link hover:underline">
          Ghi danh
        </Link>
        .
      </p>
    );
  if (page.isError) return <Alert tone="danger">{errorOf(page.error).message}</Alert>;
  const rows = page.data?.rows ?? [];
  return (
    <Table<EnrollmentRow>
      caption="Ghi danh của đơn"
      rows={rows}
      loading={page.isPending}
      rowKey={(r) => r.id}
      rowLabel={(r) => `${r.code} ${r.student_name}`}
      onRowClick={(r) => open(`/crm/ghi-danh/${r.id}`)}
      empty={<p className="py-4 text-fg-muted">Đơn chưa sinh ghi danh nào. {rule}</p>}
      columns={[
        { key: 'code', header: 'Ghi danh', cell: (r) => <span className="tabular">{r.code}</span> },
        { key: 'student', header: 'Học sinh', cell: (r) => r.student_name },
        {
          key: 'class',
          header: 'Lớp',
          cell: (r) => r.class_code ?? <span className="text-fg-muted">chưa có lớp</span>,
        },
        {
          key: 'granted',
          header: 'Giờ cấp',
          numeric: true,
          cell: (r) => (
            <span className="tabular" title={hourMinutesTitle(r.granted_hours)}>
              {hourText(r.granted_hours)}
            </span>
          ),
        },
        {
          key: 'status',
          header: 'Tình trạng',
          cell: (r) => (
            <Tag tone={statusTone(r.status_code)} dot>
              {r.status_name}
            </Tag>
          ),
        },
      ]}
    />
  );
}
