// Góc trên màn có tự lưu (Chat 08/12 23:51): «Đang lưu…» / «Đã lưu hh:mm»; lỗi thì «Chưa lưu được · Thử lại».
import { Button } from '../../ui/Button';
import { Icon } from '../../ui/icons';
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
  autoLabel = false,
  unsavedNote,
}: {
  status: AutoSaveStatus;
  onRetry: () => void;
  /** Artifact S09 (Chat 12:18 15/12): không lỗi, không đang lưu thì ghi «Đã lưu tự động ✓» (rê chuột đọc giờ lưu). */
  autoLabel?: boolean;
  /** Còn ô nhập sai nên chưa lưu («Còn 1 ô chưa lưu»): thay chữ đã lưu, để không hiểu nhầm là đã lưu hết. */
  unsavedNote?: string | undefined;
}) {
  // Luôn giữ chỗ cùng chiều cao và đủ rộng cho «Đã lưu hh:mm» (hàng xếp dòng trên điện thoại không nhảy dòng): dòng trạng thái hiện ra lúc bắt đầu lưu không được đẩy nội dung bên dưới (cú bấm vào ô điểm danh,
  // nút «Em kế» ngay lúc rời ô chữ từng rơi trật chỗ vì màn tụt xuống).
  return (
    <div className="flex min-h-8 min-w-32 items-center">
      {status.state === 'error' ? (
        <p
          role="alert"
          className="flex flex-wrap items-center gap-2 text-caption text-on-danger-subtle"
        >
          <span>Chưa lưu được: {status.message}</span>
          <Button size="sm" onClick={onRetry}>
            Thử lại
          </Button>
        </p>
      ) : (
        <p
          aria-live="polite"
          title={autoLabel && status.state === 'saved' ? `Đã lưu ${hhmm(status.at)}` : undefined}
          className="text-caption text-fg-muted"
        >
          {status.state === 'saving' ? (
            'Đang lưu…'
          ) : unsavedNote ? (
            <span className="inline-flex items-center gap-1.5 text-on-warning-subtle">
              {unsavedNote}
              <Icon name="alert" size={16} />
            </span>
          ) : autoLabel ? (
            <span className="inline-flex items-center gap-1.5 text-on-success-subtle">
              Đã lưu tự động
              <Icon name="check" size={16} className="text-success-solid" />
            </span>
          ) : status.state === 'saved' ? (
            `Đã lưu ${hhmm(status.at)}`
          ) : (
            ''
          )}
        </p>
      )}
    </div>
  );
}

/**
 * Nút «Lưu nháp» ở chân màn có tự lưu (artifact, anh chốt 14/12): chỉ bấm cho chắc, gọi đúng cơ chế tự lưu đang có
 * (không thêm hàm DB); lưu xong hiện «Đã lưu tự động ✓».
 */
export function SaveDraftButton({
  status,
  onSave,
}: {
  status: AutoSaveStatus;
  onSave: () => void;
}) {
  return (
    <div className="flex items-center gap-3">
      <Button loading={status.state === 'saving'} onClick={onSave}>
        Lưu nháp
      </Button>
      {status.state === 'saved' && (
        <span aria-live="polite" className="text-caption text-fg-muted">
          Đã lưu tự động ✓
        </span>
      )}
    </div>
  );
}
