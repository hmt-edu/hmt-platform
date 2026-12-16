import { NavLink, Outlet, useLocation } from 'react-router';
import { tabActive } from './tabActive';
import { useAuth } from '../lib/auth/authContext';
import { portalAccess, type Portal } from '../lib/auth/claims';
import { Alert } from '../ui/Feedback';
import { cn } from '../ui/cn';
import { Icon, type IconName } from '../ui/icons';
import { useOnline } from '../ui/useOnline';
import { AccountMenu } from './AccountMenu';
import { useProduct, type Product } from './useProduct';

export type ShellTab = {
  to: string;
  label: string;
  icon: IconName;
  end?: boolean;
  /** Chấm số đếm nhỏ cạnh nhãn (chuỗi đã định dạng; không có thì không hiện). */
  badge?: string | null;
  /** Mục cũng sáng khi đường dẫn bắt đầu bằng tiền tố này (màn con không nằm dưới `to`, ví dụ /gv/buoi dưới «Lịch dạy»). */
  also?: string;
};

type TabShellProps = {
  portal: Portal;
  product: Product;
  /** Tên cổng hiện trên thanh tiêu đề. */
  title: string;
  tabs: ShellTab[];
  /** Giới hạn bề rộng nội dung (cổng học tập: một cột giữa trang). */
  contentClass?: string | undefined;
};

/**
 * Khung cổng Học tập (HT-09) và Phụ huynh: khuôn K02 trên điện thoại (thanh dưới), khuôn K01 trên laptop (menu trái).
 * Cùng nội dung, cùng thành phần trên hai bố cục. Cổng Giáo viên dùng TeacherShell.
 */
export function TabShell({ portal, product, title, tabs, contentClass }: TabShellProps) {
  useProduct(product);
  const { claims } = useAuth();
  const online = useOnline();
  const viewOnly = claims ? portalAccess(claims, portal) === 'view' : false;

  return (
    <div className="flex min-h-dvh bg-canvas">
      <aside className="sticky top-0 hidden h-dvh w-60 shrink-0 flex-col border-r border-border bg-surface lg:flex">
        <p className="flex h-14 items-center border-b border-border px-3 font-display text-h3">
          Hòa Ma Toán
        </p>
        <nav aria-label={`Menu ${title}`} className="flex flex-col gap-1 p-2">
          {tabs.map((tab) => (
            <NavLink
              key={tab.to}
              to={tab.to}
              end={tab.end ?? false}
              className={({ isActive }) =>
                cn(
                  'focus-ring relative flex min-h-11 items-center gap-3 rounded-control px-3 text-body text-fg',
                  isActive ? 'bg-selected font-medium text-on-selected' : 'hover:bg-hover',
                )
              }
            >
              <Icon name={tab.icon} />
              <span>{tab.label}</span>
              <TabBadge text={tab.badge} />
            </NavLink>
          ))}
        </nav>
      </aside>

      <div className="flex min-w-0 flex-1 flex-col">
        <header className="sticky top-0 z-10 flex h-14 items-center gap-2 border-b border-border bg-surface px-4">
          <p className="min-w-0 flex-1 truncate font-display text-h3">{title}</p>
          <AccountMenu portal={portal} roleLines={claims?.branchCode ? [claims.branchCode] : []} />
        </header>
        {/* Trang có thanh hành động dính đáy (điện thoại): đệm đủ cho thanh, thanh điều hướng và khoảng thở (C-27-27). */}
        <main
          className={cn(
            'w-full min-w-0 flex-1 p-4 pb-24 max-lg:has-data-action-bar:pb-36 lg:pb-6',
            contentClass,
          )}
        >
          {!online && (
            <Alert tone="warning" title="Mất kết nối mạng" className="mb-4">
              Dữ liệu có thể chưa mới và thao tác lưu chưa gửi được. Kiểm tra mạng rồi thử lại;
              trang tự tải lại khi có mạng.
            </Alert>
          )}
          {viewOnly && (
            <Alert tone="info" className="mb-4">
              Chế độ chỉ xem: bạn xem được cổng này nhưng không thao tác.
            </Alert>
          )}
          <Outlet />
        </main>
      </div>

      <BottomBar title={title} tabs={tabs} />
    </div>
  );
}

/** Thanh dưới trên điện thoại: mỗi mục cao tối thiểu 56px, có chữ kèm biểu tượng. */
export function BottomBar({ title, tabs }: { title: string; tabs: ShellTab[] }) {
  const { pathname } = useLocation();
  return (
    <nav
      aria-label={`Thanh điều hướng ${title}`}
      className="fixed inset-x-0 bottom-0 z-10 flex border-t border-border bg-surface pb-[env(safe-area-inset-bottom)] lg:hidden"
    >
      {tabs.map((tab) => (
        <NavLink
          key={tab.to}
          to={tab.to}
          end={tab.end ?? false}
          className={({ isActive }) =>
            cn(
              'focus-ring relative flex min-h-14 min-w-0 flex-1 flex-col items-center justify-center gap-0.5 px-1 text-caption',
              tabActive(tab, isActive, pathname)
                ? 'font-semibold text-on-selected'
                : 'text-fg-muted',
            )
          }
        >
          <Icon name={tab.icon} />
          <span className="max-w-full truncate">{tab.label}</span>
          <TabBadge text={tab.badge} />
        </NavLink>
      ))}
    </nav>
  );
}

/** `inline`: chấm tròn đứng cuối dòng menu (cổng giáo viên); mặc định nổi ở góc trên phải ô. */
export function TabBadge({
  text,
  inline = false,
}: {
  text: string | null | undefined;
  inline?: boolean;
}) {
  if (!text) return null;
  return (
    <span
      data-testid="tab-badge"
      className={cn(
        'min-w-5 rounded-full bg-danger-solid px-1 text-center text-caption font-semibold text-on-solid',
        inline ? 'shrink-0' : 'absolute right-1 top-1',
      )}
    >
      {text}
    </span>
  );
}

const STUDENT_TABS: ShellTab[] = [
  { to: '/hoc', label: 'Trang chủ', icon: 'home', end: true },
  { to: '/hoc/bai-tap', label: 'Bài tập', icon: 'homework' },
  { to: '/hoc/lich', label: 'Lịch', icon: 'calendar' },
  { to: '/hoc/ket-qua', label: 'Kết quả', icon: 'results' },
  { to: '/hoc/tai-khoan', label: 'Tài khoản', icon: 'user' },
];

const PARENT_TABS: ShellTab[] = [
  { to: '/ph', label: 'Trang chủ', icon: 'home', end: true },
  { to: '/ph/ket-qua', label: 'Kết quả', icon: 'results' },
  { to: '/ph/hoc-phi', label: 'Học phí', icon: 'sales' },
  { to: '/ph/lich', label: 'Lịch', icon: 'calendar' },
  { to: '/ph/de-nghi', label: 'Đề nghị', icon: 'inbox' },
];

/** Khung cổng phụ huynh (PH-01..05): thanh dưới 5 mục; Tài khoản mở từ hình đại diện ở thanh trên (khung không vẽ mục Tài khoản). */
export function ParentShell() {
  return (
    <TabShell
      portal="ph"
      product="lms"
      title="Phụ huynh"
      tabs={PARENT_TABS}
      contentClass="mx-auto max-w-[45rem]"
    />
  );
}

/** HT-09 · Khung cổng học tập: điện thoại có thanh dưới, laptop menu trái, nội dung một cột giữa trang. */
export function StudentShell() {
  return (
    <TabShell
      portal="hoc"
      product="lms"
      title="Học tập"
      tabs={STUDENT_TABS}
      contentClass="mx-auto max-w-[45rem]"
    />
  );
}
