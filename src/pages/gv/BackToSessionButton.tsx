// Nút «‹ Về buổi dạy» ở các màn chấm (Chat 09/12 03:14): lưu nốt phần đang chờ, chốt buổi nếu đủ bước (tự lưu không chốt, mig 822),
// rồi về màn Buổi dạy. Không thêm nút mới: chỉ thay cách nút cũ chạy.
import { useNavigate } from 'react-router';
import { errorOf } from '../../lib/db';
import { Button } from '../../ui/Button';
import { useToast } from '../../ui/toastContext';
import { useCompleteSession } from './useCompleteSession';

export function BackToSessionButton({
  sessionId,
  flush,
  canComplete,
  variant = 'secondary',
  label = '‹ Về buổi dạy',
}: {
  sessionId: string;
  /** Lưu ngay phần tự lưu đang chờ; false khi lưu lỗi. */
  flush?: () => Promise<boolean>;
  /** Buổi còn Chốt lịch và người này chấm được: gọi chốt buổi. */
  canComplete: boolean;
  variant?: 'primary' | 'secondary';
  /** Chữ trên nút; artifact S09 ghi «Về Buổi dạy» không dấu ‹ (Ra soát 01:13 16/12). */
  label?: string;
}) {
  const navigate = useNavigate();
  const toast = useToast();
  const complete = useCompleteSession(sessionId);

  async function leave() {
    if (flush && !(await flush())) {
      toast({
        tone: 'warning',
        title: 'Còn thay đổi chưa lưu được. Thử lại rồi mới về buổi dạy.',
      });
      return;
    }
    if (canComplete) {
      try {
        await complete.mutateAsync();
      } catch (error) {
        toast({ tone: 'warning', title: errorOf(error).message });
      }
    }
    void navigate(`/gv/buoi/${sessionId}`);
  }

  return (
    <Button variant={variant} disabled={complete.isPending} onClick={() => void leave()}>
      {label}
    </Button>
  );
}
