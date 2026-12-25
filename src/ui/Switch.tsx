// Công tắc bật tắt (.hmt-sw: 36×20, role=switch) dùng chung. Trạng thái không chỉ dựa vào màu: trình đọc màn hình đọc aria-checked.
// `Switch`: có nhãn chữ bên trái (biểu mẫu, hộp thoại). `SwitchControl`: chỉ nút công tắc, cho ô bảng; bắt buộc `label` để đọc.
import { useId, type ReactNode } from 'react';
import { cn } from './cn';

/** Nút công tắc trần. Trong bảng chỉ để xem thì `readOnly`: không bấm được, không mờ (khác `disabled`). */
export function SwitchControl({
  checked,
  onChange,
  disabled = false,
  readOnly = false,
  label,
  labelledBy,
  describedBy,
}: {
  checked: boolean;
  onChange?: ((checked: boolean) => void) | undefined;
  disabled?: boolean | undefined;
  readOnly?: boolean | undefined;
  /** Tên đọc khi không có nhãn hiện (ô bảng: «Đang bật: Cơ hội mới»). */
  label?: string | undefined;
  labelledBy?: string | undefined;
  describedBy?: string | undefined;
}) {
  return (
    <button
      type="button"
      role="switch"
      aria-checked={checked}
      aria-label={labelledBy ? undefined : label}
      aria-labelledby={labelledBy}
      aria-describedby={describedBy}
      aria-readonly={readOnly || undefined}
      disabled={disabled}
      onClick={() => {
        if (!readOnly) onChange?.(!checked);
      }}
      className={cn(
        'focus-ring relative h-5 w-9 shrink-0 rounded-full transition-colors',
        checked ? 'bg-action' : 'bg-border-strong',
        readOnly && 'cursor-default',
        disabled && 'cursor-not-allowed opacity-50',
      )}
    >
      <span
        aria-hidden="true"
        className={cn(
          'absolute top-0.5 left-0.5 h-4 w-4 rounded-full bg-surface transition-transform',
          checked && 'translate-x-4',
        )}
      />
    </button>
  );
}

/** Công tắc có nhãn chữ bên trái, mô tả nhỏ bên dưới nhãn; `hint` là nút (i) cạnh nhãn (nơi dùng truyền vào). */
export function Switch({
  label,
  description,
  checked,
  onChange,
  disabled = false,
  hint,
}: {
  label: string;
  description?: string | undefined;
  checked: boolean;
  onChange?: ((checked: boolean) => void) | undefined;
  disabled?: boolean | undefined;
  hint?: ReactNode | undefined;
}) {
  const labelId = useId();
  const descId = useId();
  return (
    <div className="flex items-start justify-between gap-3 py-2.5">
      <div className="min-w-0">
        <p className="font-medium text-fg">
          <span id={labelId}>{label}</span>
          {hint}
        </p>
        {description && (
          <p id={descId} className="text-caption text-fg-muted">
            {description}
          </p>
        )}
      </div>
      <SwitchControl
        checked={checked}
        onChange={onChange}
        disabled={disabled}
        labelledBy={labelId}
        describedBy={description ? descId : undefined}
      />
    </div>
  );
}
