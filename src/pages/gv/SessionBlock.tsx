import type { ReactNode } from 'react';
import { cn } from '../../ui/cn';
import { Icon, type IconName } from '../../ui/icons';

const ICON_TONE = {
  brand: 'bg-brand-100 text-brand-700',
  onBrand: 'border border-brand-200 bg-surface text-brand-700',
  success: 'border border-success-subtle bg-surface text-success',
} as const;

/**
 * Một khối của màn Nội dung buổi (artifact S06): ô biểu tượng là cột trái riêng, tiêu đề và câu phụ cùng một dòng,
 * nội dung thụt vào thẳng với tiêu đề. Khung thẻ (viền, nền) do nơi gọi đặt qua className.
 */
export function SessionBlock({
  id,
  icon,
  tone,
  title,
  hint,
  className,
  children,
}: {
  id: string;
  icon: IconName;
  tone: keyof typeof ICON_TONE;
  title: ReactNode;
  hint?: ReactNode;
  className: string;
  children: ReactNode;
}) {
  return (
    <section aria-labelledby={id} className={cn('flex gap-3 p-4 short:p-3', className)}>
      <span
        className={cn(
          'flex size-10 shrink-0 items-center justify-center rounded-control short:size-8',
          ICON_TONE[tone],
        )}
      >
        <Icon name={icon} size={20} />
      </span>
      <div className="flex min-w-0 flex-1 flex-col gap-2 short:gap-1">
        <div className="flex flex-wrap items-baseline gap-x-2 gap-y-0.5">
          <h2 id={id} className="text-h4">
            {title}
          </h2>
          {hint}
        </div>
        {children}
      </div>
    </section>
  );
}
