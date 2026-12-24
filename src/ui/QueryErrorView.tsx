// Màn lỗi tải dữ liệu dùng chung: không quyền, không thấy, lỗi (có nút Thử lại; chỉ lỗi mạng mới thử lại có ích).
import { Button, ButtonLink } from './Button';
import { StateView } from './Feedback';
import { queryErrorSpec } from './queryError';

export function QueryErrorView({
  error,
  subject,
  onRetry,
  back,
}: {
  error: unknown;
  subject: string;
  onRetry: () => void;
  /** Lỗi không thử lại được (không thấy, không quyền): nút về danh sách để khỏi kẹt ở trang lỗi (Soi UX CSKH dòng 45). */
  back?: { to: string; label: string };
}) {
  const spec = queryErrorSpec(error, subject);
  return (
    <StateView
      kind={spec.kind}
      title={spec.title}
      actions={
        spec.canRetry ? (
          <Button onClick={onRetry}>Thử lại</Button>
        ) : back ? (
          <ButtonLink to={back.to}>{back.label}</ButtonLink>
        ) : undefined
      }
    >
      {spec.canRetry ? 'Kiểm tra mạng rồi bấm Thử lại.' : spec.detail}
    </StateView>
  );
}
