// Bộ lọc yêu thích «Mặc định» (CHUNG-19, ô «Dùng làm mặc định» ở hộp lưu, canvas 9933): mở màn danh sách thì tự áp
// bộ lọc người này đã đặt làm mặc định cho màn đó, thắng trạng thái ban đầu của màn (ví dụ chip «Tôi phụ trách» ở Cơ hội).
// Chỉ lấy bộ lọc của chính mình (bộ lọc dùng chung người khác đặt mặc định là mặc định của họ). Chỉ áp một lần, và chỉ khi
// người dùng chưa kịp đổi gì trong lúc chờ tải; danh sách mở từ nút liên kết của bản ghi cha thì không áp.
import { useContext, useEffect, useRef } from 'react';
import { AuthContext } from '../lib/auth/authContext';
import { useListRestored } from './listMemory';
import { useSavedFilters, type SavedFilterRow } from './savedFilters';
import type { ListState } from './types';

/** Bộ lọc mặc định của người đang đăng nhập ở màn này (nếu có). */
export function ownDefaultFilter(
  rows: SavedFilterRow[],
  userId: string | null,
): SavedFilterRow | undefined {
  if (userId === null) return undefined;
  return rows.find((r) => r.is_default && r.owner_id === userId);
}

/** Phần trạng thái người dùng tự đổi được trên màn (bỏ cột: cột là tuỳ chọn riêng của trình duyệt, xem persistColumns). */
function filterPart(state: ListState): string {
  return JSON.stringify({ ...state, columns: [] });
}

/**
 * Trạng thái sau khi áp bộ lọc mặc định: như bấm chọn trong Favorites; cột giữ như đang hiện nếu người dùng đã có cột riêng.
 */
export function applyDefaultFilter(
  empty: ListState,
  current: ListState,
  filters: Partial<ListState>,
): ListState {
  const next = { ...empty, ...filters };
  return current.columns.length > 0 ? { ...next, columns: current.columns } : next;
}

export function useDefaultFavorite(
  screenCode: string,
  empty: ListState,
  state: ListState,
  onStateChange: (next: ListState) => void,
  disabled: boolean,
): void {
  const userId = useContext(AuthContext)?.session?.user.id ?? null;
  const saved = useSavedFilters(screenCode);
  // Quay về danh sách đã nhớ (đường dẫn, Back): giữ đúng bộ lọc lúc rời đi, không áp lại bộ lọc mặc định.
  const restored = useListRestored();
  const initial = useRef(filterPart(state));
  const done = useRef(false);
  const latest = useRef({ state, onStateChange, empty });
  useEffect(() => {
    latest.current = { state, onStateChange, empty };
  });

  useEffect(() => {
    if (done.current || saved.data === undefined) return;
    done.current = true;
    if (disabled || restored) return;
    const row = ownDefaultFilter(saved.data, userId);
    const now = latest.current;
    if (!row || filterPart(now.state) !== initial.current) return;
    now.onStateChange(applyDefaultFilter(now.empty, now.state, row.filters));
  }, [saved.data, userId, disabled, restored]);
}
