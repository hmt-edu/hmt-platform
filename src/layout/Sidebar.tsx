import type { ReactNode } from 'react';
import { IconButton } from '../ui/Button';
import { cn } from '../ui/cn';

/**
 * Thanh bên tối của khuôn K01 trên laptop: đầu thanh trắng cao bằng thanh trên (.hmt-sb-head), nút thu gọn, menu cuộn riêng.
 * Dùng chung cho cổng CRM và cổng Giáo viên.
 */
export function Sidebar({
  title,
  menuLabel,
  collapsed,
  onToggle,
  children,
}: {
  title: string;
  menuLabel: string;
  collapsed: boolean;
  onToggle: () => void;
  children: ReactNode;
}) {
  return (
    <aside
      className={cn(
        'sticky top-0 hidden h-dvh shrink-0 flex-col bg-sidebar text-sidebar-fg lg:flex',
        collapsed ? 'w-sidebar-narrow' : 'w-sidebar',
      )}
    >
      <div
        className={cn(
          'flex h-topbar shrink-0 items-center border-b border-border bg-surface',
          collapsed ? 'justify-center' : 'gap-2 pr-2 pl-3.5',
        )}
      >
        {!collapsed && (
          <p className="min-w-0 flex-1 truncate font-display text-h3 font-bold text-fg">{title}</p>
        )}
        <IconButton
          icon="collapse"
          label={collapsed ? 'Mở rộng menu' : 'Thu gọn menu'}
          onClick={onToggle}
        />
      </div>
      {/* relative: chữ ẩn sr-only (absolute, «(lối tắt)» của CrmMenuGroup) phải lấy vùng cuộn này làm khung, không thì nó nằm
          ngoài đáy menu và kéo cả trang dài ra (hai thanh cuộn, Chat 09:37 29/12). */}
      <nav
        aria-label={menuLabel}
        className="relative min-h-0 flex-1 overflow-y-auto px-2.5 pt-2.5 pb-3.5"
      >
        {children}
      </nav>
    </aside>
  );
}
