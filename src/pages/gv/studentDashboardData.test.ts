import { describe, expect, it } from 'vitest';
import { exporterText, numbersText, reviewChangeTag } from './studentDashboardData';

describe('chữ của bảng số hồ sơ học sinh', () => {
  it('numbersText', () => {
    expect(numbersText([3, 11])).toBe('Buổi 3, 11');
    expect(numbersText([])).toBe('—');
  });
  it('reviewChangeTag: tăng, giảm, giữ nguyên; chưa đủ buổi thì không có nhãn', () => {
    expect(reviewChangeTag({ diff: 0.2, window: 4 })).toEqual({
      text: 'Tăng 0,2',
      tone: 'success',
    });
    expect(reviewChangeTag({ diff: -1, window: 4 })).toEqual({ text: 'Giảm 1,0', tone: 'warning' });
    expect(reviewChangeTag({ diff: 0, window: 4 })?.text).toBe('Giữ nguyên');
    expect(reviewChangeTag({ diff: null, window: 4 })).toBeNull();
  });
  it('exporterText: ghi rõ xuất thay; không có người xuất thì để trống', () => {
    expect(exporterText({ exported_by_name: 'Người giả', is_substitute: false })).toBe(
      'Xuất bởi Người giả',
    );
    expect(exporterText({ exported_by_name: 'Người giả', is_substitute: true })).toBe(
      'Xuất bởi Người giả (xuất thay)',
    );
    expect(exporterText({ exported_by_name: null, is_substitute: false })).toBeNull();
  });
});
