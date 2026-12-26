import { useEffect } from 'react';
import type { SupabaseClient } from '@supabase/supabase-js';
import { IDLE_SETTING_KEY, idleGroup, type IdleGroup, type RoleGroups } from './claims';
import { readIntSetting } from './api';
import { useAuth } from './authContext';
import { markSessionEnded } from './sessionEnd';

const LAST_ACTIVITY_KEY = 'hmt:last-activity';
const ACTIVITY_EVENTS = ['pointerdown', 'keydown', 'scroll', 'touchstart'] as const;
const MS_PER_MINUTE = 60_000; // allow-number: số mili giây trong một phút
const CHECK_EVERY_MS = 30_000; // allow-number: chu kỳ kiểm (nửa phút), không phải ngưỡng nghiệp vụ

function readLastActivity(): number | null {
  try {
    const raw = localStorage.getItem(LAST_ACTIVITY_KEY);
    return raw ? Number(raw) : null;
  } catch {
    return null;
  }
}

function writeLastActivity(): void {
  try {
    localStorage.setItem(LAST_ACTIVITY_KEY, String(Date.now()));
  } catch {
    // Trình duyệt chặn lưu trữ: chỉ kiểm trong phiên hiện tại.
  }
}

/** Đọc nhóm các vai trò của người dùng từ bảng vai trò, rồi đọc số phút của nhóm chặt nhất. */
async function readIdleLimit(
  supabase: SupabaseClient,
  roleCodes: string[],
): Promise<number | null> {
  const { data } = await supabase
    .schema('app')
    .from('role')
    .select('code, idle_group')
    .in('code', roleCodes);
  const groups: RoleGroups = {};
  for (const r of (data ?? []) as { code: string; idle_group: IdleGroup }[]) {
    groups[r.code] = r.idle_group;
  }
  return readIntSetting(supabase, IDLE_SETTING_KEY[idleGroup(roleCodes, groups)]);
}

/**
 * Tự đăng xuất khi không dùng quá số phút trong Cài đặt (nhân viên / giáo viên / học sinh).
 * Lưu lần thao tác cuối ở trình duyệt để tính cả khi đóng tab rồi mở lại.
 */
export function useIdleLogout(): void {
  const { supabase, claims, session, signOut } = useAuth();
  const roles = claims?.roles.join(',') ?? '';
  // Lần đăng nhập gần nhất cũng là một lần thao tác: không có mốc này thì người vừa đăng nhập lại sau
  // khi bị tự đăng xuất sẽ bị đăng xuất tiếp vì mốc thao tác cũ.
  const signedInAt = Date.parse(session?.user.last_sign_in_at ?? '') || null;

  useEffect(() => {
    if (!supabase || !roles) return;
    const roleList = roles.split(',');
    let limitMinutes: number | null = null;
    let cancelled = false;
    let rechecking = false;

    const isOver = (limit: number | null) => {
      // Mốc thao tác đọc lại từ localStorage mỗi lần: các thẻ cùng trình duyệt dùng chung mốc này.
      const stored = readLastActivity();
      const last =
        stored !== null && signedInAt !== null
          ? Math.max(stored, signedInAt)
          : (stored ?? signedInAt);
      return limit !== null && last !== null && Date.now() - last > limit * MS_PER_MINUTE;
    };

    // Hạn đọc lúc dựng trang có thể đã cũ: thẻ mở từ trước khi đổi tham số vẫn giữ số cũ, tự thoát sớm và
    // xoá phiên chung của mọi thẻ khác (staging 22:07 26/12/2026). Nên thấy quá hạn thì đọc lại tham số
    // và mốc thao tác chung; vẫn quá hạn mới đăng xuất. Đọc lại lỗi mạng thì giữ hạn cũ (không nới).
    const endSession = () => {
      markSessionEnded('idle', limitMinutes);
      void signOut();
    };
    const check = () => {
      if (rechecking || !isOver(limitMinutes)) return;
      rechecking = true;
      void readIdleLimit(supabase, roleList)
        .then((fresh) => {
          if (cancelled) return;
          if (fresh !== null) limitMinutes = fresh;
          if (isOver(limitMinutes)) endSession();
        })
        .finally(() => {
          rechecking = false;
        });
    };
    // Lúc dựng trang hạn vừa đọc xong nên kiểm ngay, không đọc lại; rồi mới ghi mốc thao tác của lần mở trang này.
    void readIdleLimit(supabase, roleList).then((value) => {
      if (cancelled) return;
      limitMinutes = value;
      if (isOver(limitMinutes)) {
        endSession();
        return;
      }
      writeLastActivity();
    });

    ACTIVITY_EVENTS.forEach((e) =>
      window.addEventListener(e, writeLastActivity, { passive: true }),
    );
    const timer = window.setInterval(check, CHECK_EVERY_MS);
    return () => {
      cancelled = true;
      window.clearInterval(timer);
      ACTIVITY_EVENTS.forEach((e) => window.removeEventListener(e, writeLastActivity));
    };
  }, [supabase, roles, signedInAt, signOut]);
}
