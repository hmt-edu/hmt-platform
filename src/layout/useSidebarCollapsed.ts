import { useState } from 'react';

const COLLAPSE_KEY = 'hmt:menu-thu-gon';

function readCollapsed(): boolean {
  try {
    return localStorage.getItem(COLLAPSE_KEY) === '1';
  } catch {
    return false;
  }
}

/** Thu gọn / mở rộng thanh bên (CRM và cổng Giáo viên), nhớ trong trình duyệt. */
export function useSidebarCollapsed() {
  const [collapsed, setCollapsed] = useState(readCollapsed);
  const toggle = () => {
    const next = !collapsed;
    setCollapsed(next);
    try {
      localStorage.setItem(COLLAPSE_KEY, next ? '1' : '0');
    } catch {
      // Không lưu được thì chỉ nhớ trong trang đang mở.
    }
  };
  return [collapsed, toggle] as const;
}
