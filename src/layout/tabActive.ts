import type { ShellTab } from './TabShell';

/** Mục menu đang sáng: NavLink tự khớp `to`, cộng thêm tiền tố `also`. */
export function tabActive(tab: ShellTab, isActive: boolean, pathname: string): boolean {
  return isActive || (tab.also !== undefined && pathname.startsWith(tab.also));
}
