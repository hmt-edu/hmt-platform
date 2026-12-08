import { act, renderHook } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import { useAutoSave } from './useAutoSave';

describe('useAutoSave (tự lưu cổng GV, Chat 08/12 23:51)', () => {
  it('lưu khi tới hẹn; cùng nội dung không gửi lại; báo «Đã lưu»', async () => {
    const run = vi.fn(() => Promise.resolve());
    const { result } = renderHook(() => useAutoSave({ signature: 'a', run }));
    await act(() => result.current.flush());
    await act(() => result.current.flush());
    expect(run).toHaveBeenCalledTimes(1);
    expect(result.current.status.state).toBe('saved');
    expect(result.current.pending).toBe(false);
  });

  it('không còn gì để lưu hoặc chỉ xem thì không gọi', async () => {
    const run = vi.fn(() => Promise.resolve());
    const { result, rerender } = renderHook(
      ({ sig, on }: { sig: string; on: boolean }) =>
        useAutoSave({ signature: sig, run, enabled: on }),
      { initialProps: { sig: '', on: true } },
    );
    await act(() => result.current.flush());
    rerender({ sig: 'x', on: false });
    await act(() => result.current.flush());
    expect(run).not.toHaveBeenCalled();
  });

  it('lưu lỗi: báo lỗi, còn chưa lưu; Thử lại thì gửi lại', async () => {
    const run = vi
      .fn<() => Promise<void>>()
      .mockRejectedValueOnce(new Error('Mất mạng'))
      .mockResolvedValueOnce(undefined);
    const { result } = renderHook(() => useAutoSave({ signature: 'a', run }));
    await act(() => result.current.flush());
    expect(result.current.status).toMatchObject({ state: 'error' });
    expect(result.current.pending).toBe(true);
    await act(() => result.current.flush());
    expect(run).toHaveBeenCalledTimes(2);
    expect(result.current.status.state).toBe('saved');
  });

  it('gõ chữ: hẹn sau, hẹn mới thay hẹn cũ (một lần gọi)', async () => {
    vi.useFakeTimers();
    const run = vi.fn(() => Promise.resolve());
    const { result } = renderHook(() => useAutoSave({ signature: 'a', run }));
    act(() => {
      result.current.schedule(1500);
      result.current.schedule(1500);
    });
    await act(async () => {
      await vi.advanceTimersByTimeAsync(1500);
    });
    expect(run).toHaveBeenCalledTimes(1);
    vi.useRealTimers();
  });
});
