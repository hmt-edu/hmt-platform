// Nhóm chip lọc chọn một (dòng thời gian Chatter «Tất cả / Ghi chú / Hệ thống»; danh sách Thông báo «Tất cả / Chưa đọc», Q-197).
// Chip đang chọn nền cam nhạt, chữ đậm; trạng thái đọc bằng aria-pressed, không chỉ dựa vào màu.
import { cn } from './cn';

export function ChipGroup<V extends string>({
  label,
  value,
  options,
  onChange,
}: {
  /** Tên nhóm cho trình đọc màn hình. */
  label: string;
  value: V;
  options: { value: V; label: string }[];
  onChange: (value: V) => void;
}) {
  return (
    <div role="group" aria-label={label} className="flex flex-wrap gap-1.5">
      {options.map((item) => (
        <button
          key={item.value}
          type="button"
          aria-pressed={value === item.value}
          onClick={() => onChange(item.value)}
          className={cn(
            'focus-ring tap h-control-sm rounded-full border px-3 text-caption',
            value === item.value
              ? 'border-border-selected bg-selected font-semibold text-brand-800'
              : 'border-border-strong bg-surface hover:bg-hover',
          )}
        >
          {item.label}
        </button>
      ))}
    </div>
  );
}
