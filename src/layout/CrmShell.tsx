import { useMemo, useState, useCallback } from 'react';
import { Outlet, useLocation } from 'react-router';
import { useAuth } from '../lib/auth/authContext';
import { ALL_BRANCHES } from '../nav/access';
import { useAccess } from '../nav/AccessContext';
import {
  CRM_MENU,
  routeModes,
  routeTabs,
  sidebarEntries,
  visibleMenu,
  type MenuEntry,
  type MenuGroup,
} from '../nav/crmMenu';
import { IconButton } from '../ui/Button';
import { Icon } from '../ui/icons';
import { Drawer, Select } from '../ui/Overlays';
import { ButtonLink } from '../ui/Button';
import { RouteTabs } from '../ui/RouteTabs';
import { activeSlug, shownSub } from '../nav/menuTree';
import { AccountMenu } from './AccountMenu';
import { Breadcrumbs } from './Breadcrumbs';
import { CrmMenuGroup } from './CrmMenuGroup';
import { CrumbTailContext, FilteredListContext } from './CrumbTail';
import { GlobalSearch } from './GlobalSearch';
import { NotificationBell } from './NotificationBell';
import { OpenMenuContext } from './openMenuContext';
import { Sidebar } from './Sidebar';
import { CrumbsContext, fromOf, mergeTrail, type Crumb } from './crumbTrail';
import { useProduct } from './useProduct';
import { useSidebarCollapsed } from './useSidebarCollapsed';

const crmPath = (slug: string) => (slug ? `/crm/${slug}` : '/crm');

function BranchPicker({ className }: { className?: string }) {
  const access = useAccess();
  // Người một cơ sở không chọn cơ sở: cơ sở của mình nằm ở dòng dưới tên (xem AccountMenu).
  if (!access.seesAllBranches && access.pickableBranches.length < 2) return null;
  // Ô chọn cơ sở của dữ liệu nghiệp vụ không có Hội sở CS3 (R-HT-02).
  const options = [
    { value: ALL_BRANCHES, label: 'Tất cả cơ sở' },
    ...access.pickableBranches.map((b) => ({ value: b.id, label: `${b.code} ${b.name}` })),
  ];
  return (
    <Select
      label="Cơ sở đang xem"
      icon="branch"
      value={access.selectedBranch}
      onChange={access.setSelectedBranch}
      options={options}
      className={className}
    />
  );
}

/**
 * Đường dẫn "Nhóm > Mục" của trang đang mở, lấy từ menu (cùng nguồn với thanh bên). Trang con của một mục (bản ghi, màn Tạo)
 * thêm chữ cuối `tail` do trang đặt (tên bản ghi); mục là liên kết để quay về danh sách.
 */
function useBreadcrumb(menu: MenuGroup[], tail: string | null): Crumb[] {
  const location = useLocation();
  const { pathname } = location;
  const state: unknown = location.state;
  return mergeTrail(fromOf(state), menuBreadcrumb(menu, tail, pathname), pathname);
}

/** Phần đầu đường dẫn theo ba bậc của menu: nhóm, rồi nhóm con nếu menu có hiện nhóm con đó. */
function groupCrumbs(group: MenuGroup, entry: MenuEntry): Crumb[] {
  const sub = shownSub(group, entry);
  return sub ? [{ label: group.label }, { label: sub }] : [{ label: group.label }];
}

function menuBreadcrumb(menu: MenuGroup[], tail: string | null, pathname: string): Crumb[] {
  for (const group of menu) {
    const entry = group.entries.find((e) => crmPath(e.slug) === pathname);
    if (entry) {
      if (pathname === '/crm') return [{ label: entry.label }];
      const tabParent = group.entries.find((e) => e.slug === entry.tabOf);
      const head = groupCrumbs(group, tabParent ?? entry);
      return tabParent
        ? [
            ...head,
            { label: tabParent.label, to: crmPath(tabParent.slug) },
            { label: entry.tabLabel ?? entry.label },
          ]
        : [...head, { label: entry.label }];
    }
    const parent = group.entries.find(
      (e) => e.slug !== '' && pathname.startsWith(`${crmPath(e.slug)}/`),
    );
    if (parent) {
      return [
        ...groupCrumbs(group, parent),
        { label: parent.label, to: crmPath(parent.slug) },
        { label: tail ?? '…' },
      ];
    }
  }
  if (pathname === '/crm/tai-khoan') return [{ label: 'Hồ sơ cá nhân' }];
  if (pathname.startsWith('/crm/huong-dan')) return [{ label: 'Hướng dẫn sử dụng' }];
  return [{ label: 'CRM' }];
}

/**
 * Khung ứng dụng CRM (khuôn K01 của gói): thanh bên tối 236px (thu gọn 64px) dựng từ ma trận quyền,
 * thanh trên 52px gồm đường dẫn, chọn cơ sở, chuông, tài khoản. Dưới 1024px thanh bên nằm trong ngăn kéo.
 * Ô tìm kiếm toàn hệ thống (CHUNG-11) và chuông thông báo (CHUNG-12) ở thanh trên.
 */
export function CrmShell() {
  useProduct('crm');
  const { claims } = useAuth();
  const access = useAccess();
  const [collapsed, toggleCollapsed] = useSidebarCollapsed();
  const [drawerOpen, setDrawerOpen] = useState(false);
  const openMenu = useCallback(() => setDrawerOpen(true), []);
  const menu = useMemo(() => visibleMenu(CRM_MENU, access), [access]);
  // Thanh bên: bỏ nhóm mà mọi mục người dùng thấy đều đã ẩn khỏi menu (vd chỉ có quyền các báo cáo cũ, 14.6).
  const sideMenu = useMemo(() => menu.filter((g) => sidebarEntries(g).length > 0), [menu]);
  const [tail, setTail] = useState<string | null>(null);
  const crumbs = useBreadcrumb(menu, tail);
  const location = useLocation();
  const { pathname, search } = location;
  const [filteredList, setFilteredList] = useState(false);
  // Chỉ bỏ tầng danh sách khi danh sách lọc được mở từ một bản ghi (có đường dẫn gốc).
  const dropLast = filteredList && fromOf(location.state) !== null;
  const slug = pathname.replace(/^\/crm\/?/, '');
  const tabs = routeTabs(menu, slug);
  const modes = routeModes(menu, slug);
  const crumbsValue = useMemo(
    () => ({ crumbs, here: `${pathname}${search}`, dropLast }),
    [crumbs, pathname, search, dropLast],
  );
  const branchName = access.branchName(claims?.branchCode ?? null);
  const roleLines = [access.roleNames.join(', '), branchName].filter((line): line is string =>
    Boolean(line),
  );

  const menuList = (onNavigate?: () => void) => (
    <ul className="flex flex-col gap-0.5">
      {sideMenu.map((group) => (
        <CrmMenuGroup key={group.id} group={group} onNavigate={onNavigate} />
      ))}
    </ul>
  );

  return (
    <CrumbTailContext.Provider value={setTail}>
      <FilteredListContext.Provider value={setFilteredList}>
        <CrumbsContext.Provider value={crumbsValue}>
          <div className="flex min-h-dvh bg-canvas">
            <Sidebar
              title="CRM"
              menuLabel="Menu CRM"
              collapsed={collapsed}
              onToggle={toggleCollapsed}
            >
              {collapsed ? (
                <ul className="flex flex-col items-center gap-0.5">
                  {sideMenu.map((group) => (
                    <li key={group.id}>
                      <button
                        type="button"
                        aria-label={`${group.label} (mở rộng menu)`}
                        title={group.label}
                        aria-current={activeSlug(group, pathname) !== null ? 'true' : undefined}
                        onClick={toggleCollapsed}
                        className="focus-ring flex size-10 items-center justify-center rounded-control text-sidebar-fg hover:bg-sidebar-hover hover:text-neutral-0 aria-[current=true]:border-l-[3px] aria-[current=true]:border-sidebar-marker aria-[current=true]:text-neutral-0"
                      >
                        <Icon name={group.icon} />
                      </button>
                    </li>
                  ))}
                </ul>
              ) : (
                menuList()
              )}
            </Sidebar>

            <div className="flex min-w-0 flex-1 flex-col">
              <header className="sticky top-0 z-10 flex h-topbar shrink-0 items-center gap-3 border-b border-border bg-surface px-3 lg:gap-4 lg:px-5">
                <IconButton
                  icon="menu"
                  label="Mở menu"
                  className="lg:hidden"
                  onClick={() => setDrawerOpen(true)}
                />
                <Breadcrumbs crumbs={crumbs} />
                <GlobalSearch />
                <div className="ml-auto hidden shrink-0 lg:block">
                  <BranchPicker className="w-56" />
                </div>
                <NotificationBell />
                <AccountMenu portal="crm" roleLines={roleLines} />
              </header>
              <main className="min-w-0 flex-1">
                <div className="p-4 lg:p-5">
                  {tabs.length > 0 && (
                    <RouteTabs
                      label="Các màn cùng mục"
                      items={tabs.map((t) => ({ to: crmPath(t.slug), label: t.label }))}
                      activeTo={modes[0] ? crmPath(modes[0].slug) : undefined}
                    />
                  )}
                  {modes.length > 0 && (
                    <nav aria-label="Chế độ xem" className="mb-3 flex flex-wrap gap-1">
                      {modes.map((m) => (
                        <ButtonLink
                          key={m.slug}
                          to={crmPath(m.slug)}
                          variant={m.slug === slug ? 'primary' : 'secondary'}
                          aria-current={m.slug === slug ? 'page' : undefined}
                        >
                          {m.label}
                        </ButtonLink>
                      ))}
                    </nav>
                  )}
                  <OpenMenuContext.Provider value={openMenu}>
                    <Outlet />
                  </OpenMenuContext.Provider>
                </div>
              </main>
            </div>

            <Drawer open={drawerOpen} onOpenChange={setDrawerOpen} title="CRM">
              <div className="bg-sidebar px-2.5 py-2.5 text-sidebar-fg">
                <div className="pb-2.5 [&_button]:w-full">
                  <BranchPicker className="w-full" />
                </div>
                <nav aria-label="Menu CRM">{menuList(() => setDrawerOpen(false))}</nav>
              </div>
            </Drawer>
          </div>
        </CrumbsContext.Provider>
      </FilteredListContext.Provider>
    </CrumbTailContext.Provider>
  );
}
