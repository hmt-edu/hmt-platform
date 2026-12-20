// Thẻ «Nhận xét chung cả lớp» ở bước Nhận xét HS (R-GV-21, không bắt buộc; Chat 02:42 20/12 dời từ bước Nội dung buổi sang).
// Chỉ đổi chỗ hiển thị: vẫn lưu cùng bản ghi nội dung buổi (save_session_content), nên dùng chung bản nháp và hộp xung đột với bước đó.
import { useEffect } from 'react';
import { HmtError } from '../../lib/db';
import { Button } from '../../ui/Button';
import { cn } from '../../ui/cn';
import { Alert } from '../../ui/Feedback';
import { TextAreaField } from '../../ui/Field';
import { AutoSaveStatusView } from './AutoSaveStatusView';
import { ContentConflictDialog } from './ContentConflictDialog';
import { PANEL } from './panelClass';
import type { SessionOverview } from './sessionContent';
import { SHOWN_ON_SCREEN_CODE, TEXT_SAVE_DELAY_MS, useAutoSave } from './useAutoSave';
import { useContentDraft } from './useContentDraft';

/** Trạng thái lưu của thẻ, báo lên màn để chân màn và câu hỏi rời trang tính cả ô này. */
export type CommentSave = { unsaved: boolean; onlySaving: boolean; flush: () => Promise<boolean> };

export function ClassCommentCard({
  overview,
  reload,
  onSaveState,
}: {
  overview: SessionOverview;
  reload: () => void;
  onSaveState: (state: CommentSave) => void;
}) {
  const content = useContentDraft(overview, reload);
  const { dirty, blocker, editable, saveError } = content;
  const signature = dirty && blocker === null ? JSON.stringify(content.comment) : '';
  const { status, onlySaving, flush, schedule } = useAutoSave({
    enabled: editable,
    signature,
    run: async () => {
      if (!(await content.submit(undefined, true)))
        throw new HmtError(SHOWN_ON_SCREEN_CODE, 'xem báo lỗi trên màn.');
    },
  });
  useEffect(() => {
    if (signature) schedule(TEXT_SAVE_DELAY_MS);
  }, [signature, schedule]);
  useEffect(() => {
    onSaveState({ unsaved: dirty, onlySaving, flush });
  }, [dirty, onlySaving, flush, onSaveState]);

  return (
    <section
      aria-label="Nhận xét chung của lớp"
      className={cn(PANEL, 'relative bg-surface px-4 py-3 lg:[&_textarea]:min-h-10')}
      onBlurCapture={() => void flush()}
    >
      <TextAreaField
        label="Nhận xét chung cả lớp"
        rows={1}
        value={content.comment}
        disabled={!editable}
        onChange={(event) => content.setComment(event.target.value)}
      />
      {/* Nằm cùng hàng nhãn, không chiếm thêm chiều cao. */}
      <div className="absolute top-1.5 right-4 text-right">
        {status.state !== 'idle' && status.state !== 'error' && (
          <AutoSaveStatusView status={status} onRetry={() => void flush()} />
        )}
      </div>
      {dirty && blocker !== null && (
        <p role="alert" className="text-caption text-danger">
          Chưa lưu được nhận xét chung: {blocker} Nhập ở bước Nội dung buổi trước.
        </p>
      )}
      {saveError && (
        <Alert tone={content.conflict ? 'warning' : 'danger'}>
          {saveError.message}{' '}
          {content.conflict ? (
            <Button size="sm" variant="primary" onClick={() => content.setConflictOpen(true)}>
              Chọn bản
            </Button>
          ) : (
            <Button size="sm" onClick={() => void content.submit()}>
              Thử lại
            </Button>
          )}
        </Alert>
      )}
      <ContentConflictDialog content={content} />
    </section>
  );
}
