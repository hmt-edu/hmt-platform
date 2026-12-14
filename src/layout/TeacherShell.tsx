import { TeacherBranchLabel } from '../pages/gv/TeacherBranchLabel';
import { useMemo, useState } from 'react';
import { NavLink, Outlet, useLocation } from 'react-router';
import { useAuth } from '../lib/auth/authContext';
import { portalAccess } from '../lib/auth/claims';
import { TEACHER_MENU, teacherCrumbs, teacherTrail } from '../nav/teacherNav';
import { todoBadgeText } from '../pages/gv/todoLogic';
import { useTodoCount } from '../pages/gv/useTodoCount';
import { Alert } from '../ui/Feedback';
import { cn } from '../ui/cn';
import { Icon } from '../ui/icons';
import { IconButton } from '../ui/Button';
import { useOnline } from '../ui/useOnline';
import { AccountMenu } from './AccountMenu';
import { GvBackTitle } from './GvBackTitle';
import { GvSessionTrail } from './GvSessionTrail';
import { sessionRouteOf } from './sessionRoute';
import { useClassCrumbName } from './useClassCrumbName';
import { CrumbTailContext } from './CrumbTail';
import { CrumbsContext, fromOf } from './crumbTrail';
import { NotificationBell } from './NotificationBell';
import { BottomBar, TabBadge, type ShellTab } from './TabShell';
import { useProduct } from './useProduct';
import { useSidebarCollapsed } from './useSidebarCollapsed';
import { useTeacherApp } from './teacherApp';
import { useTeacherPrefetch } from './teacherPrefetch';

const TITLE = 'Cổng Giáo viên';

function SideMenu({ tabs, collapsed }: { tabs: ShellTab[]; collapsed: boolean }) {
  return (
    <ul className="flex flex-col gap-1">
      {tabs.map((tab) => (
        <li key={tab.to}>
          <NavLink
            to={tab.to}
            end={tab.end ?? false}
            title={collapsed ? tab.label : undefined}
            className={({ isActive }) =>
              cn(
                'focus-ring tap relative flex min-h-12 items-center rounded-box text-[15px] font-semibold',
                collapsed ? 'size-12 justify-center' : 'gap-3 px-3.5',
                isActive ? 'bg-brand-50 text-brand-800' : 'text-fg hover:bg-hover',
              )
            }
          >
            <Icon name={tab.icon} className="shrink-0" />
            <span className={cn(collapsed ? 'sr-only' : 'min-w-0 flex-1 truncate')}>
              {tab.label}
            </span>
            <TabBadge text={tab.badge} />
          </NavLink>
        </li>
      ))}
    </ul>
  );
}

/** Thanh bên sáng theo canvas «Cổng Giáo viên» 10/12: dấu HMT, tên trung tâm, menu; nút thu gọn ở cuối. */
function SideBar({ tabs }: { tabs: ShellTab[] }) {
  const [collapsed, toggle] = useSidebarCollapsed();
  return (
    <aside
      className={cn(
        'sticky top-0 hidden h-dvh shrink-0 flex-col border-r border-border bg-canvas lg:flex',
        collapsed ? 'w-sidebar-narrow' : 'w-sidebar',
      )}
    >
      <div
        className={cn('flex shrink-0 items-center gap-2.5 pt-6 pb-7', collapsed ? 'px-2' : 'px-6')}
      >
        <span
          aria-hidden="true"
          className="flex size-11 shrink-0 items-center justify-center rounded-box bg-brand-600 font-display text-[15px] font-extrabold text-neutral-0"
        >
          HMT
        </span>
        <span className={cn('min-w-0', collapsed && 'sr-only')}>
          <span className="block truncate font-display text-h3 font-bold text-fg">Hòa Ma Toán</span>
          <span className="block truncate text-caption text-fg-muted">{TITLE}</span>
        </span>
      </div>
      <nav
        aria-label={`Menu ${TITLE}`}
        className={cn('min-h-0 flex-1 overflow-y-auto', collapsed ? 'px-1.5' : 'px-3.5')}
      >
        <SideMenu tabs={tabs} collapsed={collapsed} />
      </nav>
      <div className={cn('flex shrink-0 p-2', collapsed ? 'justify-center' : 'justify-end')}>
        <IconButton
          icon="collapse"
          label={collapsed ? 'Mở rộng menu' : 'Thu gọn menu'}
          onClick={toggle}
        />
      </div>
    </aside>
  );
}

/**
 * GV-01 · Khung cổng Giáo viên, ưu tiên laptop (BA mục 4, 13): từ 1024px thanh bên khuôn CRM (thu gọn được),
 * đường dẫn trên thanh trên, tài khoản ở ảnh đại diện; dưới 1024px thanh dưới 5 mục. Số việc còn nợ hiện ở «Lịch dạy».
 */
export function TeacherShell() {
  useProduct('teacher');
  useTeacherApp();
  useTeacherPrefetch();
  const { claims } = useAuth();
  const online = useOnline();
  const viewOnly = claims ? portalAccess(claims, 'gv') === 'view' : false;
  const [tail, setTail] = useState<string | null>(null);
  const location = useLocation();
  const { pathname, search } = location;
  const state: unknown = location.state;
  const className = useClassCrumbName(pathname);
  const sessionRoute = sessionRouteOf(pathname);
  const crumbsValue = useMemo(
    () => ({
      crumbs: teacherTrail(
        fromOf(state),
        teacherCrumbs(pathname, search, tail, className),
        pathname,
      ),
      here: `${pathname}${search}`,
    }),
    [pathname, search, tail, className, state],
  );
  // Trang dựng theo canvas có tiêu đề lớn riêng: Trang chủ và Lịch dạy (không lọc). Có dải báo thì giữ thanh trên để không đè.
  const canvasPage =
    (pathname === '/gv' || pathname === '/gv/lich' || pathname === '/gv/lop') &&
    crumbsValue.crumbs.length <= 1 &&
    online &&
    !viewOnly;
  const count = useTodoCount();
  const tabs = TEACHER_MENU.map((t) =>
    t.to === '/gv/lich' ? { ...t, badge: todoBadgeText(count) } : t,
  );

  return (
    <CrumbTailContext.Provider value={setTail}>
      <CrumbsContext.Provider value={crumbsValue}>
        <div className="flex min-h-dvh bg-canvas">
          {/* Khi in (Báo cáo «Xuất PDF») chỉ in nội dung, bỏ các thanh điều hướng. */}
          <div className="contents print:hidden">
            <SideBar tabs={tabs} />
          </div>

          {/* Một chặn bề rộng cho cả đầu trang và thân, căn giữa (RS-511 B2). Chat 15/12 00:52: giữ 110rem; lề thừa khi zoom nhỏ do màn tự đặt max-w hẹp, đã bỏ ở từng màn. */}
          <div className="relative mx-auto flex w-full max-w-[110rem] min-w-0 flex-1 flex-col">
            {/* Canvas 10/12: không còn dải trắng trên đầu; chuông và tài khoản ở góc phải. Trang dựng theo canvas đã có tiêu đề riêng
                nên không hiện đường dẫn một mẩu. */}
            <header
              className={cn(
                'flex min-h-topbar shrink-0 items-center justify-end gap-3 px-3 pt-2 lg:px-6 print:hidden',
                // Trang canvas: chuông và tài khoản nằm ngang hàng tiêu đề của trang (canvas S01, S02).
                canvasPage && 'lg:absolute lg:top-1 lg:right-0 lg:z-10',
              )}
            >
              {canvasPage ? (
                <div className="flex-1" />
              ) : sessionRoute ? (
                <GvSessionTrail sessionId={sessionRoute.sessionId} step={sessionRoute.step} />
              ) : (
                <GvBackTitle crumbs={crumbsValue.crumbs} />
              )}
              <TeacherBranchLabel />
              <NotificationBell within="/gv" allPath="/gv/thong-bao" />
              <AccountMenu portal="gv" roleLines={['Giáo viên']} caret />
            </header>
            {/* Trang có thanh hành động dính đáy (điện thoại): đệm đủ cho thanh, thanh điều hướng và khoảng thở (C-27-27). */}
            <main className="flex w-full min-w-0 flex-1 flex-col p-4 pb-24 max-lg:has-data-action-bar:pb-36 lg:p-5">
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
              <div className="flex min-h-0 w-full flex-1 flex-col">
                <Outlet />
              </div>
            </main>
          </div>

          <div className="contents print:hidden">
            <BottomBar title={TITLE} tabs={tabs} />
          </div>
        </div>
      </CrumbsContext.Provider>
    </CrumbTailContext.Provider>
  );
}
