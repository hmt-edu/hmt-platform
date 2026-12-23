// Soi UX CSKH dòng 36 (mig 1043): hộp Tạo phiếu Hoàn học phí hiện «Số tiền dự kiến» ngay khi chọn ghi danh, loại và
// giờ hoàn, để CSKH báo được phụ huynh và biết ngay ghi danh thiếu giá. Số do DB tính (app.preview_refund_task gọi
// đúng hàm tính hoàn phí); giao diện không tính tiền.
import { Spinner } from '../../ui/Feedback';
import { QueryErrorView } from '../../ui/QueryErrorView';
import { StopMoneyTable } from './StopMoneyPreviewSection';
import { refundPreviewArgs, type BusinessDraft } from './businessTaskForm';
import { useRefundDraftPreview } from './useTaskCreate';

export function RefundDraftPreview({
  ticketId,
  draft,
}: {
  ticketId: string;
  draft: Pick<BusinessDraft, 'enrollmentId' | 'refundKind' | 'refundHours'>;
}) {
  const args = refundPreviewArgs(draft);
  const q = useRefundDraftPreview(
    ticketId,
    args?.enrollmentId ?? '',
    args?.kind ?? '',
    args?.hours ?? null,
    args !== null,
  );
  if (!args) return null;
  if (q.isLoading) return <Spinner />;
  if (q.isError)
    return (
      <QueryErrorView error={q.error} subject="số tiền dự kiến" onRetry={() => void q.refetch()} />
    );
  return q.data ? <StopMoneyTable d={q.data} taskType="HOAN_PHI" /> : null;
}
