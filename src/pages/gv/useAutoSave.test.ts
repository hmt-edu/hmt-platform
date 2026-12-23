import { act, renderHook } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import { HmtError } from '../../lib/db';
import { AUTO_SAVE_RETRY_MS, useAutoSave } from './useAutoSave';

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

  it('lỗi mạng: tự thử lại MỘT lần sau AUTO_SAVE_RETRY_MS; lỗi nghiệp vụ thì không', async () => {
    vi.useFakeTimers();
    const net = vi
      .fn<() => Promise<void>>()
      .mockRejectedValue(new HmtError('HMT_MANG', 'Không kết nối được máy chủ.'));
    const a = renderHook(() => useAutoSave({ signature: 'a', run: net }));
    await act(() => a.result.current.flush());
    await act(async () => {
      await vi.advanceTimersByTimeAsync(AUTO_SAVE_RETRY_MS * 3);
    });
    expect(net).toHaveBeenCalledTimes(2);
    const biz = vi
      .fn<() => Promise<void>>()
      .mockRejectedValue(new HmtError('HMT_XUNG_DOT', 'Ô này vừa được người khác sửa.'));
    const b = renderHook(() => useAutoSave({ signature: 'b', run: biz }));
    await act(() => b.result.current.flush());
    await act(async () => {
      await vi.advanceTimersByTimeAsync(AUTO_SAVE_RETRY_MS * 3);
    });
    expect(biz).toHaveBeenCalledTimes(1);
    vi.useRealTimers();
  });

  it('đang lưu đúng bản trên màn thì onlySaving (rời trang khỏi hỏi); gõ thêm lúc đang lưu thì không (vẫn hỏi)', async () => {
    let release: () => void = () => undefined;
    const run = vi.fn(
      () =>
        new Promise<void>((resolve) => {
          release = resolve;
        }),
    );
    const { result, rerender } = renderHook(
      ({ sig }: { sig: string }) => useAutoSave({ signature: sig, run }),
      {
        initialProps: { sig: 'a' },
      },
    );
    let saving: Promise<boolean> = Promise.resolve(true);
    act(() => {
      saving = result.current.flush();
    });
    expect(result.current.onlySaving).toBe(true);
    rerender({ sig: 'ab' });
    expect(result.current.onlySaving).toBe(false);
    expect(result.current.pending).toBe(true);
    await act(async () => {
      release();
      await saving;
    });
  });
  it('settle: đang lưu dở thì chờ xong rồi lưu nốt phần đổi sau, mới trả về (lỗi gv-hoan-tat:288: chốt buổi chạy trước khi lưu xong)', async () => {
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
    act(() => {
      void result.current.flush(); // lần lưu do rời ô, đang chạy
    });
    rerender({ sig: 'b' }); // đổi tiếp (chọn Không giao BTVN) rồi bấm «Tiếp theo»
    // flush() lúc đang lưu trả true ngay: đây là chỗ gây lỗi.
    await expect(result.current.flush()).resolves.toBe(true);
    let settled = false;
    let done: Promise<boolean> = Promise.resolve(false);
    act(() => {
      done = result.current.settle().then((ok) => {
        settled = true;
        return ok;
      });
    });
    await act(async () => {
      await Promise.resolve();
    });
    expect(settled).toBe(false);
    await act(async () => {
      release();
      await done;
    });
    expect(settled).toBe(true);
    expect(calls).toEqual(['a', 'b']);
    expect(result.current.pending).toBe(false);
  });

  it('settle: không có gì đang chờ thì trả true, không gọi lưu', async () => {
    const run = vi.fn(() => Promise.resolve());
    const { result } = renderHook(() => useAutoSave({ signature: '', run }));
    await act(async () => {
      await expect(result.current.settle()).resolves.toBe(true);
    });
    expect(run).not.toHaveBeenCalled();
  });
});
