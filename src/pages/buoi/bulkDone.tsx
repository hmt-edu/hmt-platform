// Chọn nhiều buổi và Done hàng loạt (R-GIO-12), dùng chung cho danh sách Buổi học và lọc «Chưa hoàn tất»:
// cần Điểm danh · Duyệt; số buổi tối đa mỗi lượt là tham số session_bulk_done_max; luật loại buổi nằm ở máy chủ.
import { useState } from 'react';
import { useIntSetting } from '../../lib/db';
import { useAccess } from '../../nav/AccessContext';
import { Button } from '../../ui/Button';
import { BulkActionBar } from '../../ui/Data';
import { BulkDoneDialog } from './BulkDoneDialog';
import { sessionNoLabel } from './sessionLogic';
import { useToast } from '../../ui/toastContext';
import type { BulkFinishResult } from './sessionTypes';

/**
 * Kết quả Done hàng loạt thành một câu toast (Soi UX BUOI-01 dòng 46: thay khối vàng nằm mãi giữa thanh lọc và bảng).
 * Có buổi bị bỏ qua thì kèm lý do từng buổi và toast không tự tắt.
 */
export function bulkDoneMessage(result: BulkFinishResult): string {
  const head = `Đã chuyển ${result.done.length} buổi sang Hoàn thành, bỏ qua ${result.skipped.length}`;
  if (result.skipped.length === 0) return `${head}.`;
  const reasons = result.skipped
    .map((x) => `${x.class_code} ${sessionNoLabel(x.session_no)}: ${x.reason}`)
    .join('; ');
  return `${head}. ${reasons}`;
}

/** `listProps` trải vào ListScreen (ô tick và thanh thao tác hàng loạt), `dialog` đặt cạnh danh sách. */
export function useBulkDone(onFinished: () => void) {
  const access = useAccess();
  const canBulk = access.can('ATTENDANCE', 'DUYET');
  const bulkMax = useIntSetting('session_bulk_done_max');
  const [selected, setSelected] = useState<Set<string>>(new Set());
  const [open, setOpen] = useState(false);
  const toast = useToast();

  const listProps = canBulk
    ? {
        selected,
        onSelectedChange: setSelected,
        bulk: (
          <>
            <BulkActionBar count={selected.size} onClear={() => setSelected(new Set())}>
              <Button
                disabled={bulkMax === null || selected.size > bulkMax}
                onClick={() => setOpen(true)}
              >
                Hoàn thành hàng loạt
              </Button>
              {bulkMax !== null && selected.size > bulkMax && (
                <span className="text-caption">Mỗi lượt tối đa {bulkMax} buổi.</span>
              )}
            </BulkActionBar>
          </>
        ),
      }
    : {};

  const dialog = (
    <BulkDoneDialog
      sessionIds={[...selected]}
      open={open}
      onClose={() => setOpen(false)}
      onDone={(r) => {
        const skipped = r.skipped.length > 0;
        toast({
          tone: skipped ? 'warning' : 'success',
          title: bulkDoneMessage(r),
          sticky: skipped,
        });
        setSelected(new Set());
        onFinished();
      }}
    />
  );

  return { listProps, dialog };
}
