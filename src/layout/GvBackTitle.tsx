import { Link } from 'react-router';
import { RESTORE_LIST_STATE } from '../list/listMemory';
import { Icon } from '../ui/icons';
import type { Crumb } from './crumbTrail';

/**
 * Bên trái thanh đầu trang cổng Giáo viên, theo artifact GV11 (anh giao 09:23 14/12): «‹ Quay lại │ Tên màn» một hàng.
 * «Quay lại» về mẩu cha của đường dẫn; trang cấp 1 chỉ có tên màn. Các mẩu cha xa hơn vẫn nằm trong trang dưới dạng liên kết
 * chỉ cho đọc màn hình (đường dẫn đầy đủ không mất).
 */
export function GvBackTitle({ crumbs }: { crumbs: Crumb[] }) {
  const last = crumbs[crumbs.length - 1];
  const parentIndex = crumbs.length - 2;
  const parent = parentIndex >= 0 ? crumbs[parentIndex] : undefined;
  return (
    <nav aria-label="Đường dẫn" className="min-w-0 flex-1">
      <ol className="flex min-w-0 items-center gap-3 text-body">
        {crumbs.slice(0, Math.max(parentIndex, 0)).map((crumb, index) =>
          crumb.to ? (
            <li key={`${index}-${crumb.label}`} className="sr-only">
              <Link to={crumb.to} state={RESTORE_LIST_STATE}>
                {crumb.label}
              </Link>
            </li>
          ) : null,
        )}
        {parent?.to && (
          <li className="flex shrink-0 items-center gap-3">
            <Link
              to={parent.to}
              state={RESTORE_LIST_STATE}
              title={parent.label}
              className="focus-ring flex items-center gap-1 rounded-control font-semibold text-link hover:underline max-lg:py-3"
            >
              <Icon name="chevronLeft" size={16} />
              Quay lại
            </Link>
            <span aria-hidden="true" className="h-5 w-px bg-border" />
          </li>
        )}
        {last && (
          <li
            aria-current="page"
            className="min-w-0 truncate font-display text-h2 font-bold text-fg"
          >
            {last.label}
          </li>
        )}
      </ol>
    </nav>
  );
}
