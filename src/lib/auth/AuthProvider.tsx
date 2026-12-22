import { useCallback, useEffect, useMemo, useRef, useState, type ReactNode } from 'react';
import type { Session } from '@supabase/supabase-js';
import { queryClient } from '../query';
import { getSupabase } from '../supabase';
import { AuthContext, type AuthState } from './authContext';
import { readClaims } from './claims';
import { clearUserViewMemory } from './userViewMemory';

export function AuthProvider({ children }: { children: ReactNode }) {
  const supabase = getSupabase();
  const [session, setSession] = useState<Session | null | undefined>(supabase ? undefined : null);

  // Người đang đăng nhập trong thẻ này. Đổi người (đăng xuất, đăng nhập tài khoản khác) thì xoá bộ nhớ đệm dữ liệu: nếu không, màn còn
  // giữ kết quả của người trước (ví dụ nút Duyệt, Từ chối trống khi đổi sang Trưởng cơ sở, báo cáo Tester 2 T2-08/T2-12) và dữ liệu
  // của người trước có thể lộ cho người sau trên máy dùng chung.
  const userRef = useRef<string | null | undefined>(undefined);
  const track = useCallback((next: Session | null) => {
    const id = next?.user.id ?? null;
    if (userRef.current !== undefined && userRef.current !== id) {
      queryClient.clear();
      clearUserViewMemory(); // kiểu xem, chữ tìm kiếm đã nhớ của người trước
    }
    userRef.current = id;
    setSession(next);
  }, []);

  useEffect(() => {
    if (!supabase) return;
    void supabase.auth.getSession().then(({ data }) => track(data.session));
    const { data } = supabase.auth.onAuthStateChange((_event, next) => track(next));
    return () => data.subscription.unsubscribe();
  }, [supabase, track]);

  // Đăng xuất (nút Đăng xuất, tự thoát khi không thao tác, phiên bị thu hồi) chỉ thu hồi PHIÊN NÀY. auth-js mặc định scope «global»
  // thu hồi mọi phiên của tài khoản: thoát ở điện thoại hay một thẻ bị bỏ quên tự thoát thì máy khác, thẻ khác cùng tài khoản văng theo.
  // Thu hồi mọi phiên khi khoá, đặt lại mật khẩu, đổi email… vẫn do cơ sở dữ liệu làm (app.revoke_user_sessions, useSessionGuard bắt).
  const signOut = useCallback(async () => {
    await supabase?.auth.signOut({ scope: 'local' });
  }, [supabase]);

  const refresh = useCallback(async () => {
    await supabase?.auth.refreshSession();
  }, [supabase]);

  const value = useMemo<AuthState>(
    () => ({
      supabase,
      session,
      claims: session ? readClaims(session.access_token) : null,
      signOut,
      refresh,
    }),
    [supabase, session, signOut, refresh],
  );
  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>;
}
