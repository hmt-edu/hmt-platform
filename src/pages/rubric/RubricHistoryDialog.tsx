// CH-07 Lịch sử thay đổi của một phiên bản rubric (Soi UX Đào tạo dòng 96; mig 1064): hộp chỉ đọc, mới nhất trước,
// dựng như hộp Lịch sử thay đổi của Danh mục (QT-07). Dữ liệu từ nhật ký (rpc list_rubric_history), phân trang ở máy chủ.
import { useState } from 'react';
import { errorOf, useIntSetting } from '../../lib/db';
import { formatDateTime } from '../../lib/format';
import { Button } from '../../ui/Button';
import { Pagination } from '../../ui/Data';
import { Alert, Spinner } from '../../ui/Feedback';
import { LineTable, type LineColumn } from '../../ui/LineTable';
import { Dialog } from '../../ui/Overlays';
import { describeRubricChange, type RubricHistoryRow } from './rubricLogic';
import { useRubricHistory } from './useRubricData';

const COLUMNS: LineColumn<RubricHistoryRow>[] = [
  {
    key: 'at',
    header: 'Lúc',
    width: 'w-40',
    cell: (r) => <span className="tabular">{formatDateTime(r.at)}</span>,
  },
  { key: 'actor', header: 'Ai sửa', cell: (r) => r.actor_name ?? 'Hệ thống' },
  { key: 'change', header: 'Thay đổi', cell: (r) => describeRubricChange(r) },
];

export function RubricHistoryDialog({
  open,
  onOpenChange,
  versionId,
  versionLabel,
}: {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  versionId: string;
  versionLabel: string;
}) {
  const pageSize = useIntSetting('list_page_size_default');
  const [page, setPage] = useState(1);
  const list = useRubricHistory(versionId, (page - 1) * (pageSize ?? 0), pageSize, open);

  return (
    <Dialog
      open={open}
      onOpenChange={onOpenChange}
      title="Lịch sử thay đổi"
      description={`${versionLabel}. Ghi từ mới đến cũ. Không ai sửa hay xoá được nhật ký.`}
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
            caption="Lịch sử thay đổi rubric"
            columns={COLUMNS}
            rows={list.data.rows}
            rowKey={(r) => String(r.id)}
            empty="Chưa có lần sửa nào."
          />
          <Pagination
            page={page}
            pageSize={pageSize ?? 1}
            total={list.data.total}
            onPageChange={setPage}
          />
        </div>
      )}
    </Dialog>
  );
}
