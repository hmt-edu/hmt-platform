// Lịch dạy (GV2-03, A3): nhớ kiểu xem, khoảng lịch, tuần/tháng đang xem và bộ lọc danh sách khi giáo viên mở một buổi rồi quay lại.
// Chỉ lưu trong phiên trình duyệt (sessionStorage), của riêng máy này; đọc ghi đều bọc try/catch vì có thể bị chặn (cửa sổ riêng tư, xoá dữ liệu).
import type { ListState } from '../../list/types';
import { USER_VIEW_PREFIX } from '../../lib/auth/userViewMemory';

const KEY = `${USER_VIEW_PREFIX}gv.lich-day`;

export type RememberedView = {
  mode: 'lich' | 'ds' | 'kanban';
  calendar: 'ngay' | 'tuan' | 'thang' | null;
  monday: string;
  month: string;
  list: ListState;
  /** Ngày (giờ Việt Nam) lúc lưu: sang ngày khác thì không giữ tuần/tháng cũ. */
  savedOn: string;
};

const MODES = ['lich', 'ds', 'kanban'];
const CALENDARS = ['ngay', 'tuan', 'thang'];
const DAY = /^\d{4}-\d{2}-\d{2}$/;

function isList(value: unknown): value is ListState {
  if (typeof value !== 'object' || value === null) return false;
  const v = value as Record<string, unknown>;
  return (
    typeof v.search === 'string' &&
    typeof v.quick === 'object' &&
    v.quick !== null &&
    Array.isArray(v.conditions) &&
    Array.isArray(v.group) &&
    Array.isArray(v.columns) &&
    typeof v.dateField === 'string' &&
    typeof v.datePreset === 'string'
  );
}

/** Đọc chuỗi đã lưu; sai dạng thì bỏ (null) để màn mở như lần đầu. */
export function parseRemembered(raw: string | null): RememberedView | null {
  if (!raw) return null;
  try {
    const v: unknown = JSON.parse(raw);
    if (typeof v !== 'object' || v === null) return null;
    const o = v as Record<string, unknown>;
    if (typeof o.mode !== 'string' || !MODES.includes(o.mode)) return null;
    if (o.calendar !== null && (typeof o.calendar !== 'string' || !CALENDARS.includes(o.calendar)))
      return null;
    if (typeof o.monday !== 'string' || !DAY.test(o.monday)) return null;
    if (typeof o.month !== 'string' || !DAY.test(o.month)) return null;
    if (typeof o.savedOn !== 'string' || !DAY.test(o.savedOn)) return null;
    if (!isList(o.list)) return null;
    return o as unknown as RememberedView;
  } catch {
    return null;
  }
}

export function readRemembered(): RememberedView | null {
  try {
    return parseRemembered(window.sessionStorage.getItem(KEY));
  } catch {
    return null;
  }
}

export function writeRemembered(view: RememberedView): void {
  try {
    window.sessionStorage.setItem(KEY, JSON.stringify(view));
  } catch {
    // Không lưu được thì thôi: màn vẫn chạy bình thường.
  }
}
