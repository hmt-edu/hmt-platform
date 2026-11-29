// Bốn nút điểm danh một dòng trên laptop (khung GV2-01, HMT_COMPONENT_SPEC mục 29): biểu tượng và một từ, tên đầy đủ ở tooltip
// và aria-label. Chỉ hiển thị và báo lựa chọn; hỏi lại khi đổi sang Vắng là việc của màn gọi (R-V2-36).
import { cn } from '../../ui/cn';
import { Icon, type IconName } from '../../ui/icons';
import type { AttendanceStatus } from './attendanceLogic';

type Look = { word: string; icon: IconName | null; letter?: string; on: string };

const LOOKS: Record<string, Look> = {
  CO_MAT: { word: 'Có', icon: 'checkMark', on: 'bg-success-subtle text-on-success-subtle' },
  DI_MUON: { word: 'Muộn', icon: 'clock', on: 'bg-warning-solid text-fg' },
  VANG_CO_PHEP: { word: 'Phép', icon: null, letter: 'P', on: 'bg-info-subtle text-on-info-subtle' },
  VANG_KHONG_PHEP: { word: 'Vắng', icon: 'close', on: 'bg-danger-subtle text-on-danger-subtle' },
};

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
      className="inline-flex divide-x divide-border-strong overflow-hidden rounded-control border border-border-strong"
    >
      {statuses.map((status) => {
        const on = value === status.code;
        // Mã lạ (danh mục thêm sau): hiện tên đầy đủ, không đoán biểu tượng.
        const look: Look = LOOKS[status.code] ?? {
          word: status.name,
          icon: null,
          on: 'bg-selected text-on-selected',
        };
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
              'focus-ring tap flex h-10 items-center gap-1.5 px-3 text-body',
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
