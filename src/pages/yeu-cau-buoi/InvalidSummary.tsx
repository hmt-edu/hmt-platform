// Dải tóm tắt lỗi nhập của màn tạo yêu cầu buổi (khung BUOI07..09_loi).
import { Alert } from '../../ui/Feedback';

export function InvalidSummary({ count }: { count: number }) {
  if (count === 0) return null;
  return (
    <Alert tone="danger">Còn {count} chỗ chưa hợp lệ. Sửa các ô đỏ rồi bấm Gửi duyệt lại.</Alert>
  );
}
