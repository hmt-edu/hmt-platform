import { act, render } from '@testing-library/react';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { useEffect, useState } from 'react';
import { AuthContext, type AuthState } from '../lib/auth/authContext';
import { INITIAL_OPP_STATE, EMPTY_OPP_STATE } from '../pages/co-hoi/oppConfig';
import { applyDefaultFilter, ownDefaultFilter, useDefaultFavorite } from './defaultFavorite';
import type { SavedFilterRow } from './savedFilters';
import type { ListState } from './types';

const saved: { data: SavedFilterRow[] | undefined } = { data: undefined };
vi.mock('./savedFilters', () => ({ useSavedFilters: () => saved }));

const row = (over: Partial<SavedFilterRow>): SavedFilterRow => ({
  id: 'f1',
  owner_id: 'u1',
  name: 'Lịch hẹn hôm nay',
  filters: { quick: { appt: ['today'] } },
  is_shared: false,
  is_default: true,
  ...over,
});

const box: { state: ListState; set: (next: ListState) => void } = {
  state: INITIAL_OPP_STATE,
  set: () => undefined,
};

function Probe({ disabled = false }: { disabled?: boolean }) {
  const [state, setState] = useState<ListState>(INITIAL_OPP_STATE);
  useEffect(() => {
    box.state = state;
    box.set = setState;
  }, [state]);
  useDefaultFavorite('TS-07', EMPTY_OPP_STATE, state, setState, disabled);
  return null;
}

const auth = (id: string) => ({ session: { user: { id } } }) as unknown as AuthState;
const mount = (userId: string, disabled = false) =>
  render(
    <AuthContext.Provider value={auth(userId)}>
      <Probe disabled={disabled} />
    </AuthContext.Provider>,
  );

describe('Cơ hội mở ra có sẵn chip «Tôi phụ trách» (đợt 7 việc 2)', () => {
  it('trạng thái ban đầu của màn Cơ hội có lọc nhanh Đang chăm sóc và Tôi phụ trách, ngoài ra chưa lọc gì', () => {
    expect(INITIAL_OPP_STATE.quick).toEqual({ care: ['active'], mine: ['owner'] });
    expect({ ...INITIAL_OPP_STATE, quick: {} }).toEqual(EMPTY_OPP_STATE);
  });
});

describe('Favorites «Dùng làm mặc định» thắng trạng thái ban đầu của màn', () => {
  beforeEach(() => {
    saved.data = undefined;
  });

  it('chỉ lấy bộ lọc mặc định của chính mình, không lấy mặc định của người khác chia sẻ', () => {
    const mine = row({ id: 'a' });
    const others = row({ id: 'b', owner_id: 'u2', is_shared: true });
    expect(ownDefaultFilter([others, mine], 'u1')?.id).toBe('a');
    expect(ownDefaultFilter([others], 'u1')).toBeUndefined();
    expect(ownDefaultFilter([row({ is_default: false })], 'u1')).toBeUndefined();
  });

  it('áp như bấm chọn trong Favorites; giữ cột riêng người dùng đang có', () => {
    const next = applyDefaultFilter(
      EMPTY_OPP_STATE,
      { ...INITIAL_OPP_STATE, columns: ['code'] },
      { quick: { appt: ['today'] }, columns: ['stage'] },
    );
    expect(next.quick).toEqual({ appt: ['today'] });
    expect(next.columns).toEqual(['code']);
  });

  it('có bộ lọc mặc định: mở màn thì áp bộ lọc đó, chip Tôi phụ trách không còn', async () => {
    saved.data = [row({})];
    mount('u1');
    await act(async () => Promise.resolve());
    expect(box.state.quick).toEqual({ appt: ['today'] });
  });

  it('chưa có bộ lọc mặc định: giữ chip Tôi phụ trách', async () => {
    saved.data = [row({ is_default: false })];
    mount('u1');
    await act(async () => Promise.resolve());
    expect(box.state.quick).toEqual({ care: ['active'], mine: ['owner'] });
  });

  it('người dùng đã bỏ chip trước khi bộ lọc tải xong: không áp đè', async () => {
    const view = mount('u1');
    act(() => box.set({ ...box.state, quick: {} }));
    saved.data = [row({})];
    view.rerender(
      <AuthContext.Provider value={auth('u1')}>
        <Probe />
      </AuthContext.Provider>,
    );
    await act(async () => Promise.resolve());
    expect(box.state.quick).toEqual({});
  });

  it('mở từ nút liên kết của bản ghi cha: không áp bộ lọc mặc định', async () => {
    saved.data = [row({})];
    mount('u1', true);
    await act(async () => Promise.resolve());
    expect(box.state.quick).toEqual({ care: ['active'], mine: ['owner'] });
  });
});
