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
                // Điện thoại (dưới 640px, Chat 17:45 24/12, Tester 17:31): mục cuối co hết cỡ, cắt «…», không tràn đè ô Tìm, chuông.
                // Dòng 172 (Code F 20:39 25/12): «Tất cả t… › DN-CS9-2612-0…» vẫn cắt mã ticket. Hệ số co dưới 1 (0.2) làm flexbox
                // chỉ chia một phần chỗ thiếu, phần còn lại tràn. Nay mục cuối co bình thường (1), mục cha co rất mạnh (1000) nên co về
                // min-w-12 trước; hết chỗ thật thì mục cuối mới cắt «…», không tràn.
                last
                  ? 'min-w-0 shrink sm:min-w-24'
                  : index === crumbs.length - 2
                    ? 'min-w-12 shrink-[1000]'
                    : 'shrink-0',
                // Dưới 1400px chỉ hiện hai mục cuối (mục cha và trang hiện tại), đủ để quay lại. Dòng 172 (staging 24/12):
                // ở 1280 ô đường dẫn chỉ còn khoảng 200px, mục phân hệ không co đẩy mã bản ghi ra ngoài.
                index < crumbs.length - 2 && 'hidden min-[1400px]:flex',
                // Soát 390 đợt 2 (Chat 22:12): trang danh sách có mục cha là nhóm menu, không bấm được («Tổng quan»); trên điện thoại
                // nó chỉ chiếm chỗ («Tổng q… › Việc c…»), ẩn đi để tên trang đọc trọn.
                !last && index === crumbs.length - 2 && !crumb.to && 'max-sm:hidden',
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
                    // Điện thoại: mục cha thành nút quay lại «‹» hoặc đã ẩn (nhóm menu), không cần mũi tên trước mục cuối.
                    last && 'max-sm:hidden',
                  )}
                />
              )}
              {crumb.to && !last ? (
                <Link
                  to={crumb.to}
                  state={RESTORE_LIST_STATE}
                  title={crumb.label}
                  className={cn(
                    'focus-ring truncate text-link hover:underline max-lg:py-3',
                    // Soát 390 (Chat 21:00 24/12): mục cha chỉ còn 48px nên ra «L…», «T…» vô nghĩa; điện thoại hiện nút «‹» 44px,
                    // tên mục vẫn là tên đọc của liên kết (trình đọc màn hình, e2e tìm theo tên).
                    index === crumbs.length - 2 &&
                      'max-sm:inline-flex max-sm:size-11 max-sm:items-center max-sm:justify-center max-sm:py-0',
                  )}
                >
                  {index === crumbs.length - 2 && (
                    <Icon name="chevronLeft" size={20} className="sm:hidden" />
                  )}
                  <span className={cn(index === crumbs.length - 2 && 'max-sm:sr-only')}>
                    {crumb.label}
                  </span>
                </Link>
              ) : (
                <span
                  aria-current={last ? 'page' : undefined}
                  // Dòng 172: mẩu bị cắt «…» thì rê chuột thấy đủ (mẩu có liên kết đã có title).
                  title={crumb.label}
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
