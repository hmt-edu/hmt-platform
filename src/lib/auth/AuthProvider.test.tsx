// Đổi người đăng nhập trong cùng thẻ thì xoá bộ nhớ đệm dữ liệu (T2-08/T2-12); cùng người làm mới phiên thì giữ.
import { act, render } from '@testing-library/react';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { queryClient } from '../query';

type Listener = (event: string, session: unknown) => void;
const hooks = vi.hoisted(() => ({
  listener: null as null | ((e: string, s: unknown) => void),
  signOut: vi.fn(() => Promise.resolve({ error: null })),
}));

vi.mock('../supabase', () => {
  // Một đối tượng cố định: getSupabase trả mới mỗi lần sẽ làm useEffect chạy lại mãi.
  const client = {
    auth: {
      getSession: () =>
        Promise.resolve({ data: { session: { user: { id: 'u1' }, access_token: 'x.e30.y' } } }),
      onAuthStateChange: (cb: Listener) => {
        hooks.listener = cb;
        return { data: { subscription: { unsubscribe: () => undefined } } };
      },
      signOut: hooks.signOut,
    },
  };
  return { getSupabase: () => client };
});

import { AuthProvider } from './AuthProvider';
import { markSessionEnded, takeSessionEnded } from './sessionEnd';
import { useAuth } from './authContext';

const sessionOf = (id: string) => ({ user: { id }, access_token: 'x.e30.y' });

describe('AuthProvider: bộ nhớ đệm khi đổi người', () => {
  beforeEach(() => {
    queryClient.clear();
    hooks.listener = null;
  });

  async function mount() {
    render(<AuthProvider>{null}</AuthProvider>);
    await act(async () => {
      await Promise.resolve();
    });
    queryClient.setQueryData(['du-lieu'], 'của người trước');
  }

  it('đổi sang người khác: xoá bộ nhớ đệm', async () => {
    await mount();
    act(() => hooks.listener?.('SIGNED_IN', sessionOf('u2')));
    expect(queryClient.getQueryData(['du-lieu'])).toBeUndefined();
  });

  it('đăng xuất: xoá bộ nhớ đệm', async () => {
    await mount();
    act(() => hooks.listener?.('SIGNED_OUT', null));
    expect(queryClient.getQueryData(['du-lieu'])).toBeUndefined();
  });

  it('cùng người làm mới phiên: giữ bộ nhớ đệm', async () => {
    await mount();
    act(() => hooks.listener?.('TOKEN_REFRESHED', sessionOf('u1')));
    expect(queryClient.getQueryData(['du-lieu'])).toBe('của người trước');
  });
});

describe('AuthProvider: đăng xuất chỉ phiên này', () => {
  it('signOut gọi scope local: thoát một nơi không làm máy khác, thẻ khác cùng tài khoản văng theo', async () => {
    let signOut: (() => Promise<void>) | null = null;
    function Lay() {
      signOut = useAuth().signOut;
      return null;
    }
    render(
      <AuthProvider>
        <Lay />
      </AuthProvider>,
    );
    await act(async () => {
      await signOut?.();
    });
    expect(hooks.signOut).toHaveBeenCalledWith({ scope: 'local' });
  });
});

describe('AuthProvider: phiên mất ngoài ý người dùng thì báo hết phiên (Soi UX TS dòng 28)', () => {
  beforeEach(() => {
    hooks.listener = null;
    sessionStorage.clear();
  });

  it('làm mới phiên bị từ chối (SIGNED_OUT không do trang này): trang Đăng nhập hiện hộp hết phiên', async () => {
    render(<AuthProvider>{null}</AuthProvider>);
    await act(async () => {
      await Promise.resolve();
    });
    act(() => hooks.listener?.('SIGNED_OUT', null));
    expect(takeSessionEnded()).toEqual({ reason: 'ended', minutes: null });
  });

  it('người dùng tự bấm Đăng xuất: không hiện hộp hết phiên', async () => {
    let signOut: (() => Promise<void>) | null = null;
    function Lay() {
      signOut = useAuth().signOut;
      return null;
    }
    render(
      <AuthProvider>
        <Lay />
      </AuthProvider>,
    );
    await act(async () => {
      await Promise.resolve();
    });
    await act(async () => {
      await signOut?.();
    });
    act(() => hooks.listener?.('SIGNED_OUT', null));
    expect(takeSessionEnded()).toBeNull();
  });

  it('đã ghi lý do «không thao tác» trước: giữ nguyên, không đè thành «kết thúc» (CHUNG-09)', async () => {
    render(<AuthProvider>{null}</AuthProvider>);
    await act(async () => {
      await Promise.resolve();
    });
    markSessionEnded('idle', 60);
    act(() => hooks.listener?.('SIGNED_OUT', null));
    expect(takeSessionEnded()).toEqual({ reason: 'idle', minutes: 60 });
  });

  it('chưa đăng nhập mà nhận SIGNED_OUT: không hiện hộp', () => {
    render(<AuthProvider>{null}</AuthProvider>);
    act(() => hooks.listener?.('SIGNED_OUT', null));
    expect(takeSessionEnded()).toBeNull();
  });
});
