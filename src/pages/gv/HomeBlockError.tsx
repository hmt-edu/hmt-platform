// Trang chủ cổng Giáo viên: lỗi của khối phụ. Lỗi mạng hay máy chủ thì báo và cho Thử lại; lỗi nghiệp vụ hoặc quyền
// (thử lại cũng vậy, ví dụ phân hệ chưa bật) thì ẩn khối.
import { Button } from '../../ui/Button';
import { Alert } from '../../ui/Feedback';
import { queryErrorSpec } from '../../ui/queryError';

export function HomeBlockError({
  title,
  error,
  onRetry,
}: {
  title: string;
  error: unknown;
  onRetry: () => void;
}) {
  if (!queryErrorSpec(error, title).canRetry) return null;
  return (
    <div className="flex flex-col items-start gap-2">
      <Alert tone="warning">Chưa tải được khối «{title}». Kiểm tra mạng rồi bấm Thử lại.</Alert>
      <Button className="max-sm:min-h-target" onClick={onRetry}>
        Thử lại
      </Button>
    </div>
  );
}
