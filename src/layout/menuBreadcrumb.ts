// Đường dẫn «Nhóm › Mục» của một trang CRM, dựng từ menu (cùng nguồn với thanh bên). Tách khỏi CrmShell để kiểm thử.
import type { MenuEntry, MenuGroup } from '../nav/crmMenu';
import { shownSub } from '../nav/menuTree';
import type { Crumb } from './crumbTrail';

const crmPath = (slug: string) => (slug ? `/crm/${slug}` : '/crm');

/** Phần đầu đường dẫn theo ba bậc của menu: nhóm, rồi nhóm con nếu menu có hiện nhóm con đó. */
function groupCrumbs(group: MenuGroup, entry: MenuEntry): Crumb[] {
  const sub = shownSub(group, entry);
  return sub ? [{ label: group.label }, { label: sub }] : [{ label: group.label }];
}

export function menuBreadcrumb(menu: MenuGroup[], tail: string | null, pathname: string): Crumb[] {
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
  // Tester 18:25 25/12: danh sách Thông báo (mở từ chuông, không nằm trong menu) hiện «Thông báo», không rơi về «CRM».
  if (pathname === '/crm/thong-bao') return [{ label: 'Thông báo' }];
  if (pathname.startsWith('/crm/huong-dan')) return [{ label: 'Hướng dẫn sử dụng' }];
  return [{ label: 'CRM' }];
}
