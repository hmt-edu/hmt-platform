// Nút và chú giải bốn trạng thái điểm danh (danh mục ATTENDANCE_STATUS), dùng chung cho màn «Điểm danh» CRM và cổng Giáo viên.
// Khung GV2-01 (ghi chú cho code mục d): icon + một từ «Có / Muộn / Phép / Vắng»; tooltip và aria-label là tên đầy đủ trong danh mục.
// Mã lạ (danh mục thêm trạng thái mới) hiện tên đầy đủ, không icon.
import type { ReactNode } from 'react';
import { cn } from './cn';
import { attendanceShortLabel } from './attendanceStatusLabel';
import { Icon } from './icons';

export type AttendanceStatusOption = { value: string; label: string };

function Glyph({ code }: { code: string }): ReactNode {
  if (code === 'CO_MAT') return <Icon name="checkMark" size={16} />;
  if (code === 'DI_MUON') return <Icon name="clock" size={16} />;
  if (code === 'VANG_KHONG_PHEP') return <Icon name="close" size={16} />;
  if (code === 'VANG_CO_PHEP')
    return (
      <span aria-hidden="true" className="w-4 text-center font-semibold">
        P
      </span>
    );
  return null;
}

/** Biểu tượng + một từ của một trạng thái (dùng trong nút, chú giải, ô chỉ xem). */
export function AttendanceStatusMark({ code, name }: { code: string; name: string }) {
  return (
    <span className="inline-flex items-center gap-1 whitespace-nowrap">
      <Glyph code={code} />
      {attendanceShortLabel(code, name)}
    </span>
  );
}

/**
 * Hàng bốn nút chọn trạng thái. Bấm nút đang chọn thì gọi `onSelect` với cùng mã: màn tự quyết (bỏ chọn hay giữ).
 * `label` là tên nhóm cho trình đọc màn hình (vd «Điểm danh Nguyễn Văn A»).
 */
export function AttendanceStatusButtons({
  label,
  statuses,
  value,
  disabled,
  onSelect,
}: {
  label: string;
  statuses: AttendanceStatusOption[];
  value: string | null;
  disabled?: boolean | undefined;
  onSelect: (code: string) => void;
}) {
  return (
    // Chat 17:45 24/12 (Soi UX Đào tạo 61): điện thoại (bảng thành thẻ, dưới 640px) xếp 2×2, nút cao 44px như màn Điểm danh một buổi; rộng hơn thì một hàng.
    <div role="group" aria-label={label} className="grid grid-cols-2 gap-1 sm:flex sm:flex-nowrap">
      {statuses.map((s) => {
        const on = value === s.value;
        return (
          <button
            key={s.value}
            type="button"
            aria-pressed={on}
            aria-label={s.label}
            title={s.label}
            disabled={disabled}
            onClick={() => onSelect(s.value)}
            className={cn(
              'focus-ring inline-flex min-h-11 items-center justify-center rounded-control border px-2 text-body sm:min-h-9 sm:justify-start',
              on
                ? 'border-border-strong bg-selected font-semibold text-on-selected'
                : 'border-border bg-surface hover:bg-hover',
              disabled && 'opacity-60',
            )}
          >
            <AttendanceStatusMark code={s.value} name={s.label} />
          </button>
        );
      })}
    </div>
  );
}

/** Hàng chú giải trên bảng: biểu tượng, một từ, tên đầy đủ. */
export function AttendanceLegend({ statuses }: { statuses: AttendanceStatusOption[] }) {
  return (
    <ul
      aria-label="Chú giải điểm danh"
      className="flex flex-wrap gap-x-4 gap-y-1 text-caption text-fg-muted"
    >
      {statuses.map((s) => (
        <li key={s.value} className="inline-flex items-center gap-1">
          <AttendanceStatusMark code={s.value} name={s.label} />
          <span>= {s.label}</span>
        </li>
      ))}
    </ul>
  );
}
