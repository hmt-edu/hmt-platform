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

  it('đổi tiếp trong lúc đang lưu: chờ vẽ lại rồi mới gửi lần sau bằng hàm lưu mới (không dùng hàm của lần vẽ cũ)', async () => {
    let release: () => void = () => undefined;
    const calls: string[] = [];
    const { result, rerender } = renderHook(
      ({ sig }: { sig: string }) =>
        useAutoSave({
          signature: sig,
          run: () => {
            calls.push(sig);
            return sig === 'a' ? new Promise<void>((r) => (release = r)) : Promise.resolve();
          },
        }),
      { initialProps: { sig: 'a' } },
    );
    let first: Promise<boolean> = Promise.resolve(true);
    act(() => {
      first = result.current.flush();
    });
    rerender({ sig: 'b' });
    await act(async () => {
      await result.current.flush(); // đang lưu: hẹn lần sau
      release();
      await first;
    });
    expect(calls).toEqual(['a', 'b']);
    expect(result.current.pending).toBe(false);
  });
});
