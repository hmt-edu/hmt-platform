// Hộp báo chặn bước của buổi dạy (anh Trường 00:17, 00:19 16/12; Chat 20:07): nói rõ bước nào thiếu gì, hai nút «Mở bước …» (bước thiếu
// đầu tiên) và «Sang Chấm BTVN cũ» (bước BTVN mở tự do). Dựng trên Dialog dùng chung, không tự chế kiểu hộp.
import { useLocation } from 'react-router';
import { Button, ButtonLink } from '../../ui/Button';
import { Dialog } from '../../ui/Overlays';
import { stepPathOf, type MissingItem } from './sessionCompletion';

export function StepGateDialog({
  sessionId,
  target,
  items,
  open,
  onOpenChange,
}: {
  sessionId: string;
  /** Tên bước muốn mở («Nội dung buổi», «Gửi phụ huynh»…). */
  target: string;
  items: MissingItem[];
  open: boolean;
  onOpenChange: (open: boolean) => void;
}) {
  const { pathname } = useLocation();
  const first = items.find((item) => item.path !== null);
  const homework = stepPathOf(sessionId, 'homework');
  const close = () => onOpenChange(false);
  return (
    <Dialog
      open={open}
      onOpenChange={onOpenChange}
      threeActions
      title={`Chưa mở được bước ${target}`}
      description="Các bước phía trước còn thiếu. Chấm BTVN cũ thì làm được bất kỳ lúc nào."
      footer={
        <>
          <Button variant="secondary" onClick={close}>
            Đóng
          </Button>
          {pathname !== homework && (
            <ButtonLink to={homework} onClick={close}>
              Sang Chấm BTVN cũ
            </ButtonLink>
          )}
          {first?.path && (
            <ButtonLink to={first.path} variant="primary" onClick={close}>
              Mở bước {first.title}
            </ButtonLink>
          )}
        </>
      }
    >
      <ul className="flex flex-col gap-2 text-body">
        {items.map((item) => (
          <li key={item.key}>
            <span className="font-semibold">{item.title}:</span> {item.summary}
            {item.names.length > 0 && (
              <span className="text-fg-muted">
                {' '}
                ({item.names.join(', ')}
                {item.more > 0 ? ` và ${item.more} em khác` : ''})
              </span>
            )}
          </li>
        ))}
      </ul>
    </Dialog>
  );
}
