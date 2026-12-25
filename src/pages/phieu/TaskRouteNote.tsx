// Dòng «Sau khi gửi: ① … → ② … → bạn bấm Thực hiện» dưới hộp thoại tạo phiếu; đọc đường duyệt thật từ máy chủ (A-1205-03).
import { useAccess } from '../../nav/AccessContext';
import { routeSentence } from './routeNote';
import { useTaskRoute } from './useTaskCreate';

export function TaskRouteNote({
  ticketId,
  destBranchId = '',
  open,
}: {
  ticketId: string;
  /** Cơ sở đích khi Chuyển cơ sở; trống thì cùng cơ sở ticket. */
  destBranchId?: string;
  open: boolean;
}) {
  const access = useAccess();
  const route = useTaskRoute(ticketId, destBranchId, open);
  // Cùng cách kiểm như nút Thực hiện ở trang phiếu (TaskRecordPage); hàm DB vẫn kiểm theo cơ sở của phiếu.
  const text = routeSentence(route.data, access.can('TICKET', 'THUC_HIEN'));
  if (text === '') return null;
  return (
    <p className="text-caption text-fg-muted" data-testid="task-route-note">
      {text}
    </p>
  );
}
