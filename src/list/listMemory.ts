// Nhớ trạng thái màn danh sách (bộ lọc, Group By, tìm kiếm, sắp xếp, trang, kiểu xem) trong phiên trình duyệt (việc 15.2, anh báo 21/12):
// mở một bản ghi rồi quay về danh sách bằng đường dẫn trên thanh trên, nút «Quay lại» cổng Giáo viên hay nút Back của trình duyệt thì
// danh sách hiện lại như lúc rời đi. Bấm mục trên thanh bên (menu) thì về mặc định, như Odoo.
// Khoá: hmt.view.list.<đường dẫn + chuỗi lọc>.<khe>, mang tiền tố USER_VIEW_PREFIX để đăng xuất hay đổi người thì xoá hết.
import { useEffect, useState, type Dispatch, type SetStateAction } from 'react';
import { useInRouterContext, useLocation, useNavigationType } from 'react-router';
import { USER_VIEW_PREFIX } from '../lib/auth/userViewMemory';
import type { SortState } from '../ui/Data';
import type { ListState, ViewMode } from './types';

const LIST_PREFIX = `${USER_VIEW_PREFIX}list.`;

/** `state` gắn vào liên kết quay về danh sách (đường dẫn, «Quay lại»): danh sách đích khôi phục trạng thái đã nhớ. */
export const RESTORE_LIST_STATE = { restoreList: true } as const;

export function listMemoryKey(where: string, slot: string): string {
  return `${LIST_PREFIX}${where}.${slot}`;
}

/** Quay về bằng liên kết có cờ khôi phục, hoặc bằng Back/Forward của trình duyệt (kể cả tải lại trang). */
export function isRestoreNavigation(navigationType: string, state: unknown): boolean {
  if (navigationType === 'POP') return true;
  return typeof state === 'object' && state !== null && 'restoreList' in state
    ? state.restoreList === true
    : false;
}

function read(key: string): unknown {
  try {
    const raw = window.sessionStorage.getItem(key);
    return raw === null ? undefined : (JSON.parse(raw) as unknown);
  } catch {
    return undefined;
  }
}

function write(key: string, value: unknown): void {
  try {
    window.sessionStorage.setItem(key, JSON.stringify(value));
  } catch {
    // Không lưu được (cửa sổ riêng tư, bị chặn): màn vẫn chạy, chỉ không nhớ.
  }
}

function useWhere(): { where: string | null; restore: boolean } {
  // Ngoài Router (một số bài kiểm thử dựng thẳng thành phần danh sách): không nhớ, không khôi phục.
  // Có hay không có Router là cố định trong suốt đời thành phần nên thứ tự hook không đổi giữa các lần vẽ.
  if (!useInRouterContext()) return { where: null, restore: false };
  // eslint-disable-next-line react-hooks/rules-of-hooks
  const location = useLocation();
  // eslint-disable-next-line react-hooks/rules-of-hooks
  const navigationType = useNavigationType();
  return {
    where: `${location.pathname}${location.search}`,
    restore: isRestoreNavigation(navigationType, location.state),
  };
}

/**
 * Thay `useState` cho một phần trạng thái của màn danh sách. `slot` phân biệt các phần trong cùng màn (state, view, sort, paging).
 * `accept` kiểm dạng giá trị đã nhớ (sai dạng thì dùng giá trị đầu). Chỉ khôi phục lúc màn mở; sau đó mọi thay đổi được ghi lại.
 */
export function useListMemory<T>(
  slot: string,
  initial: T | (() => T),
  accept: (value: unknown) => boolean = () => true,
): [T, Dispatch<SetStateAction<T>>] {
  const { where, restore } = useWhere();
  const key = where === null ? null : listMemoryKey(where, slot);
  const [value, setValue] = useState<T>(() => {
    if (restore && key !== null) {
      const saved = read(key);
      if (saved !== undefined && accept(saved)) return saved as T;
    }
    return typeof initial === 'function' ? (initial as () => T)() : initial;
  });
  useEffect(() => {
    if (key !== null) write(key, value);
  }, [key, value]);
  return [value, setValue];
}

/** Màn vừa được khôi phục từ bản đã nhớ (khe `state`): bộ lọc Favorites mặc định không được đè lên. */
export function useListRestored(slot = 'state'): boolean {
  const { where, restore } = useWhere();
  const [restored] = useState(
    () => restore && where !== null && read(listMemoryKey(where, slot)) !== undefined,
  );
  return restored;
}

/** Dạng `ListState` hợp lệ (bản nhớ cũ hay bị sửa tay thì bỏ). */
export function isListState(value: unknown): boolean {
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

export const isViewMode = (value: unknown): boolean =>
  value === 'list' || value === 'kanban' || value === 'calendar';

/** Sắp xếp: null (mặc định) hoặc { key, direction }. */
export function isSortState(value: unknown): boolean {
  if (value === null) return true;
  if (typeof value !== 'object') return false;
  const v = value as Record<string, unknown>;
  return typeof v.key === 'string' && (v.direction === 'asc' || v.direction === 'desc');
}

export const isPlainObject = (value: unknown): boolean =>
  typeof value === 'object' && value !== null && !Array.isArray(value);

export const isPageNumber = (value: unknown): boolean =>
  typeof value === 'number' && Number.isInteger(value) && value >= 0;

// Ba phần hay gặp nhất của một màn danh sách, khe cố định để Favorites mặc định nhận ra màn vừa được khôi phục.
export const useRememberedListState = (initial: ListState | (() => ListState)) =>
  useListMemory<ListState>('state', initial, isListState);
export const useRememberedView = (initial: ViewMode) =>
  useListMemory<ViewMode>('view', initial, isViewMode);
export const useRememberedSort = (initial: SortState = null) =>
  useListMemory<SortState>('sort', initial, isSortState);
