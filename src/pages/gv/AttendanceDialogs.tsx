// Hai hộp thoại của điểm danh, dùng chung GV-05 và màn Buổi dạy: xác nhận đổi sang Vắng (R-V2-36) và chọn bên khi hai người cùng sửa (R-GV-09).
import { Button } from '../../ui/Button';
import { ConfirmDialog } from '../../ui/Dialogs';
import { Dialog } from '../../ui/Overlays';
import { otherEditorLabel, type AttendanceStatus } from './attendanceLogic';
import type { AttendanceDraft } from './useAttendanceDraft';

function statusName(statuses: AttendanceStatus[], code: string | null): string {
  return statuses.find((s) => s.code === code)?.name ?? 'chưa điểm danh';
}

export function AttendanceDialogs({
  attendance,
  statuses,
}: {
  attendance: AttendanceDraft;
  statuses: AttendanceStatus[];
}) {
  const { absence, conflicts, draft } = attendance;
  const editor = conflicts?.[0]?.marked_by_name ?? 'người khác';
  return (
    <>
      <ConfirmDialog
        open={absence !== null}
        onOpenChange={(open) => !open && attendance.cancelAbsence()}
        title="Đổi sang Vắng?"
        description={
          <>
            <b>{absence?.student.full_name}</b>
            <br />
            Điểm đã nhập của em này sẽ không được tính. Đổi lại Có mặt thì hiện lại.
          </>
        }
        confirmLabel="Đổi sang Vắng"
        cancelLabel="Giữ nguyên"
        onConfirm={() => attendance.confirmAbsence()}
      />

      <Dialog
        open={conflicts !== null}
        onOpenChange={(open) => !open && attendance.dismissConflicts()}
        title={`Có ô vừa được ${editor} sửa`}
        description={`Từ lúc bạn mở màn, ${editor} đã sửa các ô dưới đây. Chọn bên nào sẽ được ghi.`}
        dismissible
        footer={
          <>
            <Button onClick={() => conflicts && void attendance.takeTheirs(conflicts)}>
              {conflicts ? otherEditorLabel(conflicts) : ''}
            </Button>
            <Button
              variant="primary"
              onClick={() => conflicts && void attendance.keepMine(conflicts)}
            >
              Giữ của tôi
            </Button>
          </>
        }
      >
        <ul className="flex flex-col gap-1 text-body">
          {(conflicts ?? []).map((c) => (
            <li key={c.student_id}>
              <b>{c.full_name}</b>: của bạn {statusName(statuses, draft[c.student_id] ?? null)}, của{' '}
              {c.marked_by_name ?? 'người kia'} {statusName(statuses, c.current_status_code)}
            </li>
          ))}
        </ul>
      </Dialog>
    </>
  );
}
