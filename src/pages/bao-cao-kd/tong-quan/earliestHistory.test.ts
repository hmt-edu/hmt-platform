import { describe, expect, it } from 'vitest';
import { earliestHistory } from './data';

describe('Ngày bắt đầu lịch sử giai đoạn (Lô 1 báo cáo)', () => {
  it('lấy ngày sớm nhất trong các cơ sở, bỏ cơ sở chưa có lịch sử', () => {
    expect(
      earliestHistory([
        { id: 'a', code: 'CS1', history_start: '2026-12-15', average: null },
        { id: 'b', code: 'CS2', history_start: null, average: null },
        { id: 'c', code: 'CS4', history_start: '2026-12-10', average: null },
      ]),
    ).toBe('2026-12-10');
  });

  it('chưa cơ sở nào có lịch sử hoặc chưa tải xong thì null (giữ câu chữ chung)', () => {
    expect(
      earliestHistory([{ id: 'a', code: 'CS1', history_start: null, average: null }]),
    ).toBeNull();
    expect(earliestHistory(undefined)).toBeNull();
  });
});
