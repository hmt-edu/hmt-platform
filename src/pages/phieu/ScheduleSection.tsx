// Khối «Nội dung đổi lịch» trên màn phiếu (A-1205-03): Quản lý cơ sở thấy đúng hành động, buổi hoặc lớp nào, ngày giờ mới đã chọn lúc tạo, không chỉ «Lý do».
import { formatDate } from '../../lib/format';
import { DetailField, DetailSection } from '../../record/Detail';
import type { TaskDetail } from './phieuTypes';
import { scheduleRows } from './scheduleBlock';
import type { ScheduleSession } from './scheduleTaskForm';
import { useTaskOptions } from './useTaskCreate';

export function ScheduleSection({
  task,
  ticketId,
  canReadOptions,
}: {
  task: TaskDetail;
  ticketId: string;
  canReadOptions: boolean;
}) {
  // Tên buổi, lớp lấy từ danh sách buổi sắp tới của ticket (cùng nguồn hộp thoại tạo phiếu); đọc không được thì chỉ bỏ dòng buổi/lớp.
  const options = useTaskOptions(ticketId, canReadOptions);
  const sessions = (options.data?.sessions ?? []) as ScheduleSession[];
  const classes = new Map(
    (options.data?.enrollments ?? [])
      .filter((x) => x.class_id !== null && x.class_code !== null)
      .map((x) => [x.class_id as string, x.class_code as string] as const),
  );
  const rows = scheduleRows(task.payload, sessions, classes, formatDate);
  return (
    <DetailSection title="Nội dung đổi lịch">
      {rows.map((r) => (
        <DetailField key={r.label} label={r.label} mode="view" value={r.value} />
      ))}
      {task.payload.action === 'DOI_CA' && (
        <p className="text-caption text-fg-muted">
          Đổi ca cố định chỉ ghi nhận: người làm tự đổi Time Table ở Sửa lớp sau khi phiếu được
          duyệt.
        </p>
      )}
    </DetailSection>
  );
}
