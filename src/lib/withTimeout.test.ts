import { afterEach, describe, expect, it, vi } from 'vitest';
import { TimeoutError, withTimeout } from './withTimeout';

afterEach(() => {
  vi.useRealTimers();
});

describe('withTimeout (tải quyền quá lâu thì báo lỗi, Chat 21:25 22/12)', () => {
  it('trả kết quả khi xong trước hạn', async () => {
    await expect(withTimeout(Promise.resolve(7), 1000)).resolves.toBe(7);
  });
  it('quá hạn thì từ chối bằng TimeoutError có câu tiếng Việt', async () => {
    vi.useFakeTimers();
    const never = new Promise<number>(() => {});
    const result = withTimeout(never, 1000);
    vi.advanceTimersByTime(1000);
    await expect(result).rejects.toBeInstanceOf(TimeoutError);
    await expect(result).rejects.toThrow('Máy chủ trả lời quá lâu. Bấm Thử lại.');
  });
  it('lỗi của lượt gọi gốc giữ nguyên', async () => {
    await expect(withTimeout(Promise.reject(new Error('mạng hỏng')), 1000)).rejects.toThrow(
      'mạng hỏng',
    );
  });
});
