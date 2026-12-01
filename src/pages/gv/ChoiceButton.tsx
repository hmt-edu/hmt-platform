// Nút CHỌN của cổng giáo viên (mức 1–5, trạng thái BTVN, cách chấm, em đang chấm): B-30-81, NX-7 và RO-1.
// Đang chọn = lớp CHON_NHOM chung với Code A (token nền chọn, viền chọn), KHÔNG tô cam đặc như nút hành động chính.
// Khác ui/Button: khi khoá (buổi chỉ xem) vẫn giữ dấu «đang chọn», để thấy mức đã chấm. Không dùng cho nút hành động.
import type { ButtonHTMLAttributes, ReactNode } from 'react';
import { cn } from '../../ui/cn';
import { CHON_NHOM } from './chonNhom';

const BASE =
  'focus-ring tap inline-flex items-center justify-center gap-1.5 rounded-control border px-2 text-caption whitespace-nowrap transition-colors duration-150 select-none';

const SIZE = {
  /** Cao 32px như nút nhỏ. */
  sm: 'h-control-sm',
  /** Vùng chạm 44px ở điện thoại, 36px trên laptop (mức 1–5). */
  touch: 'h-11 min-w-11 lg:h-9 lg:min-w-9',
} as const;

export function ChoiceButton({
  selected,
  disabled = false,
  size = 'sm',
  className,
  children,
  ...rest
}: {
  selected: boolean;
  disabled?: boolean;
  size?: keyof typeof SIZE;
  className?: string;
  children: ReactNode;
} & Omit<ButtonHTMLAttributes<HTMLButtonElement>, 'type' | 'disabled' | 'aria-pressed'>) {
  return (
    <button
      {...rest}
      type="button"
      disabled={disabled}
      aria-pressed={selected}
      className={cn(
        BASE,
        SIZE[size],
        'font-medium',
        disabled
          ? 'cursor-not-allowed border-border bg-surface-subtle text-fg-disabled'
          : 'border-border-strong bg-surface text-fg hover:bg-hover',
        // aria-pressed thắng cả kiểu khoá: chỉ xem vẫn thấy ô đã chọn (RO-1).
        CHON_NHOM,
        className,
      )}
    >
      {children}
    </button>
  );
}
