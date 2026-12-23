import type { ReactNode } from 'react';
import { cn } from './cn';

/**
 * Thanh hành động dính đáy màn của cổng giáo viên (điện thoại): nút Lưu nằm trong tầm ngón cái, ngay trên thanh điều hướng dưới.
 * Đặt làm phần tử CUỐI của trang. Trên laptop dính sát đáy cửa sổ.
 */
export function StickyActionBar({
  children,
  stacked = false,
  className,
}: {
  children: ReactNode;
  /** Các nút xếp dọc, giãn hết chiều ngang (Điểm danh). */
  stacked?: boolean;
  /** Lớp thêm (ví dụ `lg:flex-nowrap` khi chân phải giữ một dòng trên laptop). */
  className?: string | undefined;
}) {
  return (
    <div
      data-action-bar
      className={cn(
        'sticky bottom-16 z-[5] -mx-4 mt-auto flex gap-3 border-t border-border bg-surface px-4 py-2 lg:bottom-0 lg:-mb-5',
        stacked ? 'flex-col gap-1' : 'flex-wrap items-center justify-end',
        className,
      )}
    >
      {children}
    </div>
  );
}
