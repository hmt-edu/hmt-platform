// Hộp «hai người cùng sửa» của nội dung buổi (khung GV06_xung_dot): chọn bên nào thì bên đó được ghi.
import { Button } from '../../ui/Button';
import { Spinner } from '../../ui/Feedback';
import { Dialog } from '../../ui/Overlays';
import type { ContentDraft } from './useContentDraft';

export function ContentConflictDialog({ content }: { content: ContentDraft }) {
  return (
    <Dialog
      open={content.conflictOpen}
      onOpenChange={content.setConflictOpen}
      title="Có ô vừa được người khác sửa"
      description="Từ lúc bạn mở màn, có người đã sửa các ô dưới đây. Chọn bên nào sẽ được ghi."
      dismissible
      footer={
        <>
          <Button onClick={() => content.takeTheirs()} disabled={!content.theirsLoaded}>
            Lấy của người kia
          </Button>
          <Button
            variant="primary"
            onClick={() => content.keepMine()}
            disabled={!content.theirsLoaded}
          >
            Giữ của tôi
          </Button>
        </>
      }
    >
      {content.theirsLoaded ? (
        <ul className="flex flex-col gap-2 text-body">
          {content.cells.map((c) => (
            <li key={c.key}>
              <b>{c.label}</b>
              <br />
              Của bạn: {c.mine || 'trống'}
              <br />
              Của người kia: {c.theirs || 'trống'}
            </li>
          ))}
        </ul>
      ) : (
        <Spinner label="Đang lấy bản mới" />
      )}
    </Dialog>
  );
}
