// Việc cả buổi ở màn Nhận xét HS (canvas «Cổng Giáo viên» S07, Chat duyệt 10/12): xuất báo cáo lớp (R-GV-22), «Kiểm và
// hoàn tất» sau giờ kết thúc (R-GV-19, nút phụ), gửi ticket sửa nhận xét khi buổi đã Hoàn thành.
import { useState } from 'react';
import { useBoolSetting } from '../../lib/db';
import { Button } from '../../ui/Button';
import { cn } from '../../ui/cn';
import { ClassReportExport } from './ClassReportExport';
import { CompleteDialog } from './CompleteDialog';
import { hasEnded } from './sessionProgress';
import { EditTicketDialog } from './SessionTicketDialogs';
import { useSessionOverview } from './useSessionContent';

export function ReviewSessionActions({
  sessionId,
  unsaved,
  ticketLabel = 'Gửi ticket sửa nhận xét',
  ticketOnly = false,
  blocked,
}: {
  sessionId: string;
  /** Còn phần nhận xét chưa lưu: lưu xong mới xuất. */
  unsaved: boolean;
  /** Lý do khoá «Xuất báo cáo lớp» và «Kiểm và hoàn tất» (buổi không còn em nào); không có thì nút mở bình thường. */
  blocked?: string | undefined;
  /** Màn Chấm kiểm tra ghi «sửa điểm» (RS-511 T4). */
  ticketLabel?: string;
  /**
   * Màn Chấm kiểm tra (artifact S08): đang chấm thì đầu trang không có nút nào (xuất nằm ở menu ⌄ ở chân, Chat 03:24 15/12);
   * buổi đã Hoàn thành thì còn «Xuất báo cáo lớp» và nút gửi ticket. Không có «Kiểm và hoàn tất».
   */
  ticketOnly?: boolean;
}) {
  const overview = useSessionOverview(sessionId).data;
  const requiresReview = useBoolSetting('session_done_requires_review');
  const [dialog, setDialog] = useState<'complete' | 'ticket' | null>(null);
  if (!overview) return null;
  const { status_code: status } = overview;
  if (status !== 'DA_CHOT' && status !== 'DONE') return null;
  if (ticketOnly && status !== 'DONE') return null;
  return (
    <div className="flex flex-wrap justify-end gap-2">
      {(!ticketOnly || status === 'DONE') && (
        <ClassReportExport sessionId={sessionId} disabled={unsaved} blocked={blocked} />
      )}
      {!ticketOnly && status === 'DA_CHOT' && hasEnded(overview, new Date()) && (
        // Buổi rỗng: khoá như «Đánh dấu đã xong» (aria-disabled + title = lý do, bấm không làm gì) để còn rê chuột đọc được.
        <Button
          aria-disabled={blocked ? 'true' : undefined}
          title={blocked}
          className={cn(blocked && 'cursor-not-allowed opacity-45')}
          onClick={() => !blocked && setDialog('complete')}
        >
          Kiểm và hoàn tất
        </Button>
      )}
      {status === 'DONE' && (
        <Button icon="headset" onClick={() => setDialog('ticket')}>
          {ticketLabel}
        </Button>
      )}
      <CompleteDialog
        overview={overview}
        unsaved={unsaved}
        requiresReview={requiresReview}
        open={dialog === 'complete'}
        onOpenChange={(open) => setDialog(open ? 'complete' : null)}
      />
      {dialog === 'ticket' && (
        <EditTicketDialog
          overview={overview}
          preferred="NHAN_XET"
          onClose={() => setDialog(null)}
        />
      )}
    </div>
  );
}
