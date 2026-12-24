import { Link } from 'react-router';
import { cn } from '../ui/cn';
import { RESTORE_LIST_STATE } from '../list/listMemory';
import { Icon } from '../ui/icons';
import type { Crumb } from './crumbTrail';

/** Đường dẫn trên thanh trên (CRM và cổng Giáo viên): mọi mẩu có địa chỉ đều bấm được, mẩu cuối là trang đang mở. */
export function Breadcrumbs({ crumbs }: { crumbs: Crumb[] }) {
  return (
    <nav aria-label="Đường dẫn" className="min-w-0 flex-1">
      <ol className="flex min-w-0 items-center gap-1.5 text-body text-fg-muted">
        {crumbs.map((crumb, index) => {
          const last = index === crumbs.length - 1;
          return (
            <li
              key={`${index}-${crumb.label}`}
              className={cn(
                'flex items-center gap-1.5',
                // Soi UX Đào tạo dòng 28: thiếu chỗ thì mục cha ngay trước (thường là mã dài) cắt trước, mục cuối co ít hơn.
                // Dòng 164: mục cha giữ tối thiểu min-w-16 (trước đó co về 0 khi mục cuối dài, thành mục trống «› ›»).
                // Dòng 172: mục cuối co ít (shrink 0.2) để mã bản ghi còn đọc được; mục cha co trước tới min-w-12.
                // Điện thoại (dưới 640px, Chat 17:45 24/12, Tester 17:31): mục cuối co hết cỡ, cắt «…», không tràn đè ô Tìm, chuông.
                last
                  ? 'min-w-0 shrink sm:min-w-24 sm:shrink-[0.2]'
                  : index === crumbs.length - 2
                    ? 'min-w-12'
                    : 'shrink-0',
                // Dưới 1400px chỉ hiện hai mục cuối (mục cha và trang hiện tại), đủ để quay lại. Dòng 172 (staging 24/12):
                // ở 1280 ô đường dẫn chỉ còn khoảng 200px, mục phân hệ không co đẩy mã bản ghi ra ngoài.
                index < crumbs.length - 2 && 'hidden min-[1400px]:flex',
              )}
            >
              {index > 0 && (
                <Icon
                  name="chevronRight"
                  size={16}
                  // Tester 17:31: dưới 1400px các mục đầu ẩn nên mục cha đứng đầu; mũi tên trước nó thành dấu «›» thừa, ẩn đi.
                  className={cn(
                    'shrink-0',
                    !last && index === crumbs.length - 2 && 'hidden min-[1400px]:block',
                  )}
                />
              )}
              {crumb.to && !last ? (
                <Link
                  to={crumb.to}
                  state={RESTORE_LIST_STATE}
                  className="focus-ring truncate text-link hover:underline max-lg:py-3"
                >
                  {crumb.label}
                </Link>
              ) : (
                <span
                  aria-current={last ? 'page' : undefined}
                  className={cn('min-w-0 truncate', last && 'font-semibold text-fg')}
                >
                  {crumb.label}
                </span>
              )}
            </li>
          );
        })}
      </ol>
    </nav>
  );
}
