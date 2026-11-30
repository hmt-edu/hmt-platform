// Bốn nút điểm danh một dòng trên laptop (khung GV2-01, HMT_COMPONENT_SPEC mục 29): biểu tượng và một từ, tên đầy đủ ở tooltip
// và aria-label. Chỉ hiển thị và báo lựa chọn; hỏi lại khi đổi sang Vắng là việc của màn gọi (R-V2-36).
import { cn } from '../../ui/cn';
import { Icon } from '../../ui/icons';
import type { AttendanceStatus } from './attendanceLogic';
import { attendanceLook } from './attendanceLook';

export function AttendanceSegment({
  studentName,
  statuses,
  value,
  disabled = false,
  onChange,
}: {
  studentName: string;
  /** Danh mục trạng thái máy chủ trả, giữ đúng thứ tự. */
  statuses: AttendanceStatus[];
  value: string | null;
  disabled?: boolean;
  /** Bấm lại nút đang chọn thì trả null (về «chưa điểm danh»). */
  onChange: (code: string | null) => void;
}) {
  return (
    <div
      role="radiogroup"
      aria-label={`Trạng thái của ${studentName}`}
      // Điện thoại: lưới bốn nút cao 56px; laptop: một dải liền cao 40px (GHI_CHU_CHO_CODE mục a, d).
      className="grid w-full grid-cols-4 divide-x divide-border-strong overflow-hidden rounded-control border border-border-strong lg:inline-flex lg:w-auto"
    >
      {statuses.map((status) => {
        const on = value === status.code;
        const look = attendanceLook(status);
        return (
          <button
            key={status.code}
            type="button"
            role="radio"
            aria-checked={on}
            aria-label={status.name}
            title={status.name}
            disabled={disabled}
            onClick={() => onChange(on ? null : status.code)}
            className={cn(
              'focus-ring tap flex h-14 flex-col items-center justify-center gap-0.5 px-1 text-body lg:h-10 lg:flex-row lg:gap-1.5 lg:px-3',
              on ? cn('font-bold', look.on) : 'bg-surface text-fg-muted hover:bg-hover',
              disabled && 'cursor-not-allowed opacity-60',
            )}
          >
            {look.icon && <Icon name={look.icon} className="shrink-0" />}
            {look.letter && (
              <span
                aria-hidden="true"
                className="flex size-4 items-center justify-center rounded-sm border border-current text-caption font-bold"
              >
                {look.letter}
              </span>
            )}
            {look.word}
          </button>
        );
      })}
    </div>
  );
}
