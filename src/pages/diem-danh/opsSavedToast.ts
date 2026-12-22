// Soi UX Đào tạo (dòng 64, BUOI-15 Điểm danh): bấm trạng thái là lưu ngay nhưng trước chỉ đổi màu nút. Nay lưu xong có toast ngắn
// kèm Hoàn tác: đặt lại trạng thái cũ ('' = trống, bấm lại đúng ô đang chọn thì xoá về trống, mig 973, nextOpsStatus).
import type { AttendanceStatusOption } from '../../ui/AttendanceStatus';

export type OpsSavedToast = { title: string; undoCode: string };

export function opsSavedToast(
  studentName: string,
  next: string,
  previous: string | null,
  statuses: AttendanceStatusOption[],
): OpsSavedToast {
  const name = statuses.find((s) => s.value === next)?.label ?? next;
  return {
    title:
      next === '' ? `Đã bỏ điểm danh ${studentName}` : `Đã lưu điểm danh ${studentName}: ${name}`,
    undoCode: previous ?? '',
  };
}
