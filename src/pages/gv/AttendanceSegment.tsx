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
      // Điện thoại: lưới bốn nút cao 56px, liền nhau; laptop: bốn nút vuông bo góc nền nhạt chỉ có biểu tượng (artifact S05).
      className="grid w-full grid-cols-4 divide-x divide-border-strong overflow-hidden rounded-control border border-border-strong lg:inline-flex lg:w-auto lg:gap-2 lg:divide-x-0 lg:overflow-visible lg:border-0"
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
              'focus-ring tap flex h-14 flex-col items-center justify-center gap-0.5 px-1 text-body lg:size-10 lg:rounded-control lg:border lg:border-border-strong lg:px-0',
              on
                ? cn('font-bold', look.on)
                : cn('max-lg:bg-surface max-lg:text-fg-muted lg:hover:brightness-95', look.off),
              disabled && 'cursor-not-allowed opacity-60',
            )}
          >
            {look.icon && <Icon name={look.icon} className="shrink-0" />}
            <span className={cn(look.icon && 'lg:sr-only')}>{look.word}</span>
          </button>
        );
      })}
    </div>
  );
}
