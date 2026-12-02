// Lịch dạy (GV2-03_dt): quay lại từ Buổi dạy thì giữ vị trí cuộn. Chỉ trong phiên trình duyệt, cùng chỗ với scheduleViewMemory; đọc ghi bọc try/catch.
import { useEffect, useRef } from 'react';
import { USER_VIEW_PREFIX } from '../../lib/auth/userViewMemory';

const KEY = `${USER_VIEW_PREFIX}gv.lich-day.scroll`;

function read(): number {
  try {
    const n = Number(window.sessionStorage.getItem(KEY));
    return Number.isFinite(n) && n > 0 ? n : 0;
  } catch {
    return 0;
  }
}

function write(y: number): void {
  try {
    window.sessionStorage.setItem(KEY, String(Math.round(y)));
  } catch {
    // Không lưu được thì thôi.
  }
}

/**
 * Lưu vị trí cuộn của trang khi rời màn (và khi đóng tab) và khôi phục MỘT lần khi `ready` (dữ liệu đã tải, trang đủ cao).
 * `enabled` false (máy tính, hoặc mở bằng đường dẫn có chủ đích) thì không khôi phục và không lưu.
 */
export function useScrollMemory(ready: boolean, enabled: boolean): void {
  const restored = useRef(false);
  useEffect(() => {
    if (!enabled) return undefined;
    const save = () => write(window.scrollY);
    window.addEventListener('pagehide', save);
    return () => {
      save();
      window.removeEventListener('pagehide', save);
    };
  }, [enabled]);
  useEffect(() => {
    if (!enabled || !ready || restored.current) return;
    restored.current = true;
    const y = read();
    if (y > 0) window.scrollTo({ top: y, behavior: 'instant' });
  }, [enabled, ready]);
}
