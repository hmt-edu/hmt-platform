// BUOI-12 Done hàng loạt (hộp thoại K08, R-GIO-12): một lý do bắt buộc cho cả lượt. Luật loại buổi nằm ở máy chủ (app.bulk_finish_sessions).
// Mở hộp thì xem trước ở máy chủ (mig 965, Soi UX BUOI-01): nêu số buổi sẽ hoàn thành và buổi bị loại kèm lý do; nút đếm đúng số buổi đủ điều kiện.
import { useState } from 'react';
import { errorOf } from '../../lib/db';
import { FormDialog } from '../../ui/Dialogs';
import { TextAreaField } from '../../ui/Field';
import { Alert, Spinner } from '../../ui/Feedback';
import { sessionNoLabel } from './sessionLogic';
import type { BulkFinishResult } from './sessionTypes';
import { useBulkFinish, useBulkFinishPreview } from './useSessionData';

type Props = {
  sessionIds: string[];
  onClose: () => void;
  onDone: (result: BulkFinishResult) => void;
};

export function BulkDoneDialog({ open, ...props }: Props & { open: boolean }) {
  // Dựng lại mỗi lần mở để ô lý do trống.
  return open ? <Body {...props} /> : null;
}

function Body({ sessionIds, onClose, onDone }: Props) {
  const bulk = useBulkFinish();
  const preview = useBulkFinishPreview(sessionIds);
  const ready = preview.data?.ready.length ?? 0;
  const skipped = preview.data?.skipped ?? [];
  const [reason, setReason] = useState('');
  const [error, setError] = useState<string | null>(null);

  async function submit() {
    setError(null);
    try {
      onDone(await bulk.mutateAsync({ sessionIds, reason: reason.trim() }));
      onClose();
    } catch (e) {
      setError(errorOf(e).message);
    }
  }

  return (
    <FormDialog
      open
      onOpenChange={(o) => !o && onClose()}
      title="Hoàn thành hàng loạt"
      confirmLabel={preview.data ? `Hoàn thành ${ready} buổi` : 'Hoàn thành'}
      cancelLabel="Đóng"
      canSubmit={reason.trim() !== '' && ready > 0}
      busy={bulk.isPending}
      error={error}
      onSubmit={() => void submit()}
    >
      <div className="flex flex-col gap-3">
        <p className="text-body">
          Bỏ qua điều kiện khớp hai cột, nội dung buổi, nhận xét, bài tập và điểm. Buổi giáo viên
          chưa điểm danh đủ sẽ bị loại. Buổi Hoàn thành còn thiếu nội dung hoặc nhận xét được gắn cờ
          Thiếu nhận xét.
        </p>
        {preview.isPending && <Spinner label="Đang kiểm các buổi đã chọn…" />}
        {preview.isError && <Alert tone="danger">{errorOf(preview.error).message}</Alert>}
        {preview.data && (
          <Alert tone={skipped.length > 0 ? 'warning' : 'info'}>
            <b>
              Sẽ hoàn thành {ready} buổi
              {skipped.length > 0 ? ` · Bị loại ${skipped.length} buổi` : ''}.
            </b>
            {skipped.length > 0 && (
              <ul className="list-disc pl-5">
                {skipped.map((x) => (
                  <li key={x.session_id}>
                    {x.class_code} {sessionNoLabel(x.session_no)}: {x.reason}
                  </li>
                ))}
              </ul>
            )}
          </Alert>
        )}
        <TextAreaField
          label="Lý do"
          required
          value={reason}
          onChange={(e) => setReason(e.target.value)}
        />
      </div>
    </FormDialog>
  );
}
