// Thẻ khối ở trang Phiếu Test (bố cục anh Trường duyệt 01/12): viền, đầu đề nền riêng; ô trống ghi «Chưa có» chữ mờ.
import type { ReactNode } from 'react';
import { cn } from '../../ui/cn';

export function TestCard({
  title,
  className,
  children,
}: {
  title: string;
  className?: string | undefined;
  children: ReactNode;
}) {
  return (
    <section
      aria-label={title}
      className={cn('min-w-0 overflow-hidden rounded-box border border-border', className)}
    >
      <h3 className="border-b border-border bg-surface-subtle px-4 py-2 text-caption font-semibold tracking-wide uppercase">
        {title}
      </h3>
      <div className="flex flex-col gap-3 px-4 py-3">{children}</div>
    </section>
  );
}

/** Giá trị khi xem: trống thì «Chưa có» chữ mờ. */
export function OrNone({ value }: { value: ReactNode }) {
  return value === '' || value === null || value === undefined ? (
    <span className="text-fg-muted">Chưa có</span>
  ) : (
    value
  );
}
