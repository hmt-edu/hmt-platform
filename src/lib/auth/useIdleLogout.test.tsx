// Tự thoát khi không thao tác (R-HT-03): thẻ mở từ trước khi đổi tham số hạn phiên giữ số cũ trong bộ nhớ.
// Lỗi staging 22:07 26/12/2026: thẻ cũ giữ 60 phút tự thoát và xoá phiên chung, kéo thẻ khác (đã đọc 1440) văng theo.
// Sửa: thấy quá hạn thì đọc lại tham số và mốc thao tác chung, vẫn quá hạn mới đăng xuất.
import { act, renderHook } from '@testing-library/react';
import { afterEach, beforeEach, describe, expect, it, vi, type Mock } from 'vitest';

const hooks = vi.hoisted<{
  limit: number | null;
  readCount: number;
  signOut: Mock<() => Promise<void>>;
  signedInAt: string;
}>(() => ({
  limit: 60,
  readCount: 0,
  signOut: vi.fn(() => Promise.resolve()),
  signedInAt: '',
}));

vi.mock('./api', () => ({
  readIntSetting: () => {
    hooks.readCount += 1;
    return Promise.resolve(hooks.limit);
  },
}));

// Bảng vai trò: ADMIN thuộc nhóm nhân viên (staff).
const supabase = {
  schema: () => ({
    from: () => ({
      select: () => ({
        in: () => Promise.resolve({ data: [{ code: 'ADMIN', idle_group: 'staff' }] }),
      }),
    }),
  }),
};

vi.mock('./authContext', () => ({
  useAuth: () => ({
    supabase,
    claims: { roles: ['ADMIN'] },
    session: { user: { last_sign_in_at: hooks.signedInAt } },
    signOut: hooks.signOut,
  }),
}));

import { useIdleLogout } from './useIdleLogout';
import { takeSessionEnded } from './sessionEnd';

const MINUTE = 60_000; // allow-number: mili giây một phút (bài kiểm)

async function flush() {
  await act(async () => {
    for (let i = 0; i < 20; i += 1) await Promise.resolve(); // allow-number: đủ lượt chờ chuỗi promise
  });
}

async function openTab() {
  const tab = renderHook(() => useIdleLogout());
  await flush();
  return tab;
}

async function passMinutes(minutes: number) {
  await act(() => {
    vi.advanceTimersByTime(minutes * MINUTE);
    return Promise.resolve();
  });
  await flush();
}

describe('Tự thoát khi không thao tác: đọc lại hạn trước khi đăng xuất', () => {
  beforeEach(() => {
    vi.useFakeTimers();
    vi.setSystemTime(new Date('2026-12-26T14:07:00Z'));
    hooks.signedInAt = new Date('2026-12-26T14:07:00Z').toISOString(); // vừa đăng nhập
    hooks.limit = 60; // allow-number: hạn mặc định của bản chính (mig 0011)
    hooks.readCount = 0;
    hooks.signOut.mockClear();
    localStorage.clear();
    sessionStorage.clear();
  });
  afterEach(() => {
    vi.useRealTimers();
  });

  it('hai thẻ: thẻ cũ giữ 60, tham số đã đổi 1440 thì không thẻ nào đăng xuất', async () => {
    const oldTab = await openTab(); // đọc 60 lúc mở
    hooks.limit = 1440; // allow-number: đổi tham số (staging Q-203)
    const newTab = await openTab(); // đọc 1440
    await passMinutes(61); // allow-number: quá 60 phút không thao tác
    expect(hooks.signOut).not.toHaveBeenCalled();
    expect(takeSessionEnded()).toBeNull();
    oldTab.unmount();
    newTab.unmount();
  });

  it('thẻ cũ giữ 60, tham số vẫn 60: vẫn đăng xuất khi quá hạn, ghi lý do 60 phút', async () => {
    const tab = await openTab();
    await passMinutes(61); // allow-number: quá 60 phút không thao tác
    expect(hooks.signOut).toHaveBeenCalledTimes(1);
    expect(takeSessionEnded()).toEqual({ reason: 'idle', minutes: 60 });
    tab.unmount();
  });

  it('thẻ khác vừa có thao tác (mốc chung trong localStorage): chưa đăng xuất', async () => {
    const tab = await openTab();
    await passMinutes(50); // allow-number: chưa tới hạn
    localStorage.setItem('hmt:last-activity', String(Date.now())); // thẻ khác vừa bấm
    await passMinutes(20); // allow-number: tính từ lần mở đã quá 60, tính từ thao tác chung thì chưa
    expect(hooks.signOut).not.toHaveBeenCalled();
    tab.unmount();
  });

  it('đọc lại tham số lỗi (null): giữ hạn cũ, không nới, vẫn đăng xuất', async () => {
    const tab = await openTab();
    hooks.limit = null;
    await passMinutes(61); // allow-number: quá 60 phút không thao tác
    expect(hooks.signOut).toHaveBeenCalledTimes(1);
    tab.unmount();
  });

  it('chưa quá hạn thì không đọc lại tham số mỗi lần kiểm', async () => {
    const tab = await openTab();
    const afterOpen = hooks.readCount;
    await passMinutes(30); // allow-number: chưa tới hạn
    expect(hooks.readCount).toBe(afterOpen);
    tab.unmount();
  });

  it('mở lại thẻ sau khi đã quá hạn: đăng xuất ngay lúc mở, không bị mốc của lần mở này che', async () => {
    localStorage.setItem('hmt:last-activity', String(Date.now() - 61 * MINUTE)); // allow-number: thao tác cuối 61 phút trước
    hooks.signedInAt = new Date(Date.now() - 120 * MINUTE).toISOString(); // allow-number: đăng nhập 2 giờ trước
    const tab = await openTab();
    expect(hooks.signOut).toHaveBeenCalledTimes(1);
    tab.unmount();
  });
});
