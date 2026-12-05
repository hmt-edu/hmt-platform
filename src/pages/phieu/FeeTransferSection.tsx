// Khối «Chuyển phí» trên màn phiếu (A-1205-03): kiểu chuyển và bảng tính để Quản lý cơ sở, Kế toán thấy giá trị chuyển, giờ tặng huỷ trước khi duyệt.
// Số do DB tính (app.preview_fee_transfer_task), giao diện không tính tiền; tính lại lúc thực hiện nên đây là số tham khảo.
import { DetailField, DetailSection } from '../../record/Detail';
import { Alert, Spinner } from '../../ui/Feedback';
import { QueryErrorView } from '../../ui/QueryErrorView';
import { FEE_TRANSFER_KINDS } from './businessTaskForm';
import { FeeTransferTable } from './FeeTransferTable';
import { useFeeTransferTaskPreview } from './useTaskCreate';

export function FeeTransferSection({
  taskId,
  kindCode,
  showTable,
}: {
  taskId: string;
  kindCode: string | undefined;
  /** Chỉ phiếu còn mở (Nháp, Chờ duyệt, Đã duyệt) mới tính lại bảng; phiếu đã xong thì chỉ ghi kiểu chuyển. */
  showTable: boolean;
}) {
  const q = useFeeTransferTaskPreview(taskId, showTable);
  const kind = FEE_TRANSFER_KINDS.find((k) => k.value === kindCode)?.label ?? '';
  return (
    <DetailSection title="Chuyển phí">
      <DetailField label="Kiểu chuyển" mode="view" value={kind} />
      {showTable && q.isLoading && <Spinner />}
      {showTable && q.isError && (
        <QueryErrorView
          error={q.error}
          subject="bảng tính chuyển phí"
          onRetry={() => void q.refetch()}
        />
      )}
      {showTable && q.data && q.data.error === null && <FeeTransferTable preview={q.data} />}
      {showTable && q.data && q.data.error !== null && (
        <Alert tone="warning">
          Chưa tính được bảng chuyển phí: {q.data.error}. Kiểm tra lại ghi danh và đơn nhận trước
          khi duyệt.
        </Alert>
      )}
      <p className="text-caption text-fg-muted">
        Ghi danh cũ dừng; giờ mua còn lại × giá sau ưu đãi giữ thành số dư khách hàng, không trừ
        phí, không tự hoàn tiền; giờ tặng còn lại bị huỷ. Số dư chưa trừ vào đơn nhận; Kế toán dùng
        số dư ở màn Đơn hàng.
      </p>
    </DetailSection>
  );
}
