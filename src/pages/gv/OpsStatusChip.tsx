// Cột «Vận hành» của bảng điểm danh (R-DD-05, GHI_CHU_CHO_CODE mục d): chip biểu tượng chỉ xem;
// chỉ chuyển vàng kèm chữ «Lệch» khi khác điểm danh của giáo viên.
import { cn } from '../../ui/cn';
import { Icon } from '../../ui/icons';
import type { AttendanceStatus } from './attendanceLogic';
import { attendanceLook } from './attendanceLook';

export function OpsStatusChip({
  statuses,
  opsCode,
  teacherCode,
}: {
  statuses: AttendanceStatus[];
  opsCode: string | null;
  teacherCode: string | null;
}) {
  const status = statuses.find((s) => s.code === opsCode);
  if (!status) {
    return (
      <span className="text-fg-muted">
        <span aria-hidden="true">—</span>
        <span className="sr-only">Vận hành chưa ghi</span>
      </span>
    );
  }
  const look = attendanceLook(status);
  const differs = teacherCode !== null && teacherCode !== status.code;
  const label = `Vận hành: ${status.name}${differs ? ', lệch với giáo viên' : ''}`;
  return (
    <span className="inline-flex flex-col items-center gap-0.5" title={label}>
      <span
        aria-hidden="true"
        className={cn(
          'flex size-7 items-center justify-center rounded-full text-caption font-bold',
          differs
            ? 'bg-warning-subtle text-on-warning-subtle ring-2 ring-warning-solid'
            : 'bg-surface-subtle text-fg-muted',
        )}
      >
        {look.icon ? <Icon name={look.icon} /> : (look.letter ?? look.word.slice(0, 1))}
      </span>
      {differs && (
        <span aria-hidden="true" className="text-caption font-semibold text-on-warning-subtle">
          Lệch
        </span>
      )}
      <span className="sr-only">{label}</span>
    </span>
  );
}
