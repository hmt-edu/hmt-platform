// CH-10 Lịch sử thay đổi mục tiêu tháng: chỉ đọc, mới nhất trước, phân trang ở máy chủ (rpc list_sales_target_history).
// Cùng khuôn hộp Lịch sử thay đổi của QT-09.
import { useState } from 'react';
import { errorOf, useIntSetting } from '../../lib/db';
import { formatDateTime, formatNumber } from '../../lib/format';
import { Button } from '../../ui/Button';
import { Pagination } from '../../ui/Data';
import { Alert, Spinner } from '../../ui/Feedback';
import { LineTable, type LineColumn } from '../../ui/LineTable';
import { Dialog } from '../../ui/Overlays';
import { formatRate, KIND_LABEL, monthLabel, type SalesTargetHistoryRow } from './salesTargetLogic';
import { useSalesTargetHistory } from './useSalesTargets';

function valueText(r: SalesTargetHistoryRow, value: string | null): string {
  if (value === null || value === '') return '—';
  const n = Number(value);
  if (r.kind === 'HS_MOI') return formatNumber(n);
  // Mig 1075: tỉ lệ tái tục lưu phần nghìn, hiện %.
  if (r.kind === 'TI_LE_TAI_TUC') return `${formatRate(n)}%`;
  return `${formatNumber(n)} đ`;
}

export function SalesTargetHistoryDialog({
  open,
  onOpenChange,
  branchId,
  branchName,
}: {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  branchId: string | undefined;
  branchName: string;
}) {
  const pageSize = useIntSetting('list_page_size_default');
  const [paging, setPaging] = useState({ key: '', page: 1 });
  const pagingKey = branchId ?? '';
  const page = paging.key === pagingKey ? paging.page : 1;
  const list = useSalesTargetHistory(branchId, (page - 1) * (pageSize ?? 0), pageSize, open);
  const rows = list.data?.rows ?? [];

  const columns: LineColumn<SalesTargetHistoryRow>[] = [
    {
      key: 'at',
      header: 'Lúc',
      width: 'w-40',
      cell: (r) => <span className="tabular">{formatDateTime(r.at)}</span>,
    },
    { key: 'actor', header: 'Ai sửa', cell: (r) => r.actor_name ?? 'Hệ thống' },
    { key: 'month', header: 'Tháng', width: 'w-24', cell: (r) => monthLabel(r.target_month) },
    { key: 'staff', header: 'Nhân viên', cell: (r) => r.staff_name ?? '—' },
    { key: 'kind', header: 'Loại', cell: (r) => KIND_LABEL[r.kind] },
    { key: 'old', header: 'Số cũ', align: 'right', cell: (r) => valueText(r, r.old_value) },
    { key: 'new', header: 'Số mới', align: 'right', cell: (r) => valueText(r, r.new_value) },
  ];

  return (
    <Dialog
      open={open}
      onOpenChange={onOpenChange}
      title="Lịch sử thay đổi"
      description={`Mục tiêu tháng của ${branchName}, ghi từ mới đến cũ. Không ai sửa hay xoá được nhật ký.`}
      wide
      footer={<Button onClick={() => onOpenChange(false)}>Đóng</Button>}
    >
      {list.isError ? (
        <Alert tone="danger">{errorOf(list.error).message}</Alert>
      ) : list.isPending ? (
        <Spinner />
      ) : (
        <div className="flex flex-col gap-3">
          <LineTable
            wrap
            caption="Lịch sử thay đổi mục tiêu tháng"
            columns={columns}
            rows={rows}
            rowKey={(r) => String(r.id)}
            empty="Chưa có lần sửa nào."
          />
          <Pagination
            page={page}
            pageSize={pageSize ?? 1}
            total={list.data?.total ?? 0}
            onPageChange={(next) => setPaging({ key: pagingKey, page: next })}
          />
        </div>
      )}
    </Dialog>
  );
}
