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
import { useOnline } from '../ui/useOnline';
import { AccountMenu } from './AccountMenu';
import { Breadcrumbs } from './Breadcrumbs';
import { useClassCrumbName } from './useClassCrumbName';
import { CrumbTailContext } from './CrumbTail';
import { CrumbsContext, fromOf } from './crumbTrail';
import { Sidebar } from './Sidebar';
import { BottomBar, TabBadge, type ShellTab } from './TabShell';
import { useProduct } from './useProduct';
import { useSidebarCollapsed } from './useSidebarCollapsed';
import { useTeacherApp } from './teacherApp';
import { useTeacherPrefetch } from './teacherPrefetch';

const TITLE = 'Cổng Giáo viên';

function SideMenu({ tabs, collapsed }: { tabs: ShellTab[]; collapsed: boolean }) {
  return (
    <ul className={cn('flex flex-col gap-0.5', collapsed && 'items-center')}>
      {tabs.map((tab) => (
        <li key={tab.to} className={cn(!collapsed && 'w-full')}>
          <NavLink
            to={tab.to}
            end={tab.end ?? false}
            title={collapsed ? tab.label : undefined}
            className={({ isActive }) =>
              cn(
                'focus-ring tap relative flex items-center rounded-control border-l-[3px] text-body font-medium hover:bg-sidebar-hover hover:text-neutral-0',
                collapsed ? 'size-10 justify-center' : 'min-h-9 gap-2.5 py-2 pr-2.5 pl-[7px]',
                isActive
                  ? 'border-sidebar-marker bg-sidebar-hover font-bold text-neutral-0'
                  : 'border-transparent text-sidebar-fg',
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
  const [collapsed, toggleCollapsed] = useSidebarCollapsed();
  const [tail, setTail] = useState<string | null>(null);
  const location = useLocation();
  const { pathname, search } = location;
  const state: unknown = location.state;
  const className = useClassCrumbName(pathname);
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
            <Sidebar
              title="Giáo viên"
              menuLabel={`Menu ${TITLE}`}
              collapsed={collapsed}
              onToggle={toggleCollapsed}
            >
              <SideMenu tabs={tabs} collapsed={collapsed} />
            </Sidebar>
          </div>

          <div className="flex min-w-0 flex-1 flex-col">
            <header className="sticky top-0 z-10 flex h-topbar shrink-0 items-center gap-3 border-b border-border bg-surface px-3 lg:px-5 print:hidden">
              <Breadcrumbs crumbs={crumbsValue.crumbs} />
              <AccountMenu portal="gv" roleLines={claims?.branchCode ? [claims.branchCode] : []} />
            </header>
            {/* Trang có thanh hành động dính đáy (điện thoại): đệm đủ cho thanh, thanh điều hướng và khoảng thở (C-27-27). */}
            <main className="mx-auto w-full max-w-[90rem] min-w-0 flex-1 p-4 pb-24 max-lg:has-data-action-bar:pb-36 lg:p-5">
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

          <div className="contents print:hidden">
            <BottomBar title={TITLE} tabs={tabs} />
          </div>
        </div>
      </CrumbsContext.Provider>
    </CrumbTailContext.Provider>
  );
}
