// Dải «Còn thiếu» của màn Buổi dạy (khung GV2-01_con_thieu, GV2-01_qua_han): Alert dùng chung và nút nhảy tới em còn thiếu.
import { Button } from '../../ui/Button';
import { Alert } from '../../ui/Feedback';
import type { MissingNotice } from './sessionProgress';

export function MissingAlert({
  notice,
  onJump,
}: {
  notice: MissingNotice;
  onJump: (studentName: string) => void;
}) {
  const { jumpTo } = notice;
  return (
    <Alert tone={notice.tone}>
      <div className="flex flex-wrap items-center gap-x-4 gap-y-1">
        <p className="min-w-0">
          <b>{notice.title}</b> {notice.text}
        </p>
        {jumpTo !== null && (
          <Button variant="text" size="sm" onClick={() => onJump(jumpTo)}>
            Nhảy tới {jumpTo}
          </Button>
        )}
      </div>
    </Alert>
  );
}
