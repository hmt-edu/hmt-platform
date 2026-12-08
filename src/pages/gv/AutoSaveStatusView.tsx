// Góc trên màn có tự lưu (Chat 08/12 23:51): «Đang lưu…» / «Đã lưu hh:mm»; lỗi thì «Chưa lưu được · Thử lại».
import { Button } from '../../ui/Button';
import type { AutoSaveStatus } from './useAutoSave';

const hhmm = (d: Date) =>
  d.toLocaleTimeString('vi-VN', {
    hour: '2-digit',
    minute: '2-digit',
    timeZone: 'Asia/Ho_Chi_Minh',
  });

export function AutoSaveStatusView({
  status,
  onRetry,
}: {
  status: AutoSaveStatus;
  onRetry: () => void;
}) {
  if (status.state === 'idle') return null;
  if (status.state === 'error')
    return (
      <p
        role="alert"
        className="flex flex-wrap items-center gap-2 text-caption text-on-danger-subtle"
      >
        <span>Chưa lưu được: {status.message}</span>
        <Button size="sm" onClick={onRetry}>
          Thử lại
        </Button>
      </p>
    );
  return (
    <p aria-live="polite" className="text-caption text-fg-muted">
      {status.state === 'saving' ? 'Đang lưu…' : `Đã lưu ${hhmm(status.at)}`}
    </p>
  );
}
