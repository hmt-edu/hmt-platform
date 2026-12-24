import { describe, expect, it } from 'vitest';
import { rowHeight } from './rowHeight';

describe('Chiều cao thẻ báo cáo theo hàng (Chat 15:48 24/12)', () => {
  it('cả hàng trống: thẻ thấp lại theo nội dung', () => {
    expect(rowHeight(true)).toBe('hauto');
    expect(rowHeight(true, 'h360')).toBe('hauto');
  });
  it('chặn: hàng còn thẻ có số thì giữ chiều cao chung, không lệch hàng', () => {
    expect(rowHeight(false)).toBe('h320');
    expect(rowHeight(false, 'h360')).toBe('h360');
  });
});
