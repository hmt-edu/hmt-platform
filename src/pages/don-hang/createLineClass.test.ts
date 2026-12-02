import { describe, expect, it } from 'vitest';
import { pickLabel, quotationLineClasses, type LinePick } from './createLineClass';

const pick: LinePick = { classId: 'c1', classCode: 'LOP-A', date: '2026-12-07' };

describe('chọn lớp lúc tạo đơn', () => {
  it('nhãn ô Lớp · ngày vào', () => {
    expect(pickLabel(pick)).toContain('LOP-A');
    expect(pickLabel(pick)).toContain('2026');
  });
  it('chỉ gửi dòng còn giữ và đã chọn lớp', () => {
    expect(quotationLineClasses({ 1: pick, 2: { ...pick, classId: 'c2' } }, [2, 3])).toEqual([
      { line_no: 2, class_id: 'c2', enrol_start_date: '2026-12-07' },
    ]);
  });
  it('không dòng nào chọn lớp thì null để gọi như trước', () => {
    expect(quotationLineClasses({}, [1, 2])).toBeNull();
    expect(quotationLineClasses({ 1: pick }, [2])).toBeNull();
  });
});
