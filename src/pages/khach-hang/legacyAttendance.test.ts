import { describe, expect, it } from 'vitest';
import {
  legacyFilterLabel,
  legacyMonthOptions,
  legacySinceLabel,
  legacyStateLabel,
  legacyTime,
} from './legacyAttendance';

describe('tab Điểm danh cũ của hồ sơ học sinh (mig 1104)', () => {
  it('cột Điểm danh: Có mặt, Nghỉ kèm ký hiệu, ký hiệu khác giữ nguyên chữ của tệp', () => {
    expect(legacyStateLabel({ state: 'CO_MAT', symbol: 'x' })).toBe('Có mặt');
    expect(legacyStateLabel({ state: 'NGHI', symbol: 'P' })).toBe('Nghỉ (P)');
    expect(legacyStateLabel({ state: 'NGHI', symbol: 'KP' })).toBe('Nghỉ (KP)');
    expect(legacyStateLabel({ state: null, symbol: 'M' })).toBe('M');
  });

  it('giờ bắt đầu bỏ giây; không có giờ thì để trống', () => {
    expect(legacyTime('18:30:00')).toBe('18:30');
    expect(legacyTime(null)).toBe('');
  });

  it('dòng tổng: «Tổng từ tháng 6/2026», không có số 0 đầu tháng như khung', () => {
    expect(legacySinceLabel('2026-06-01')).toBe('Tổng từ tháng 6/2026');
    expect(legacySinceLabel('2026-11-01')).toBe('Tổng từ tháng 11/2026');
    expect(legacySinceLabel(null)).toBe('Tổng');
  });

  it('nhãn bộ lọc đang chọn ghép tháng và môn; không lọc thì rỗng', () => {
    expect(legacyFilterLabel('2026-10-01', 'Toán')).toBe('Tháng 10/2026 · Toán');
    expect(legacyFilterLabel('2026-10-01', null)).toBe('Tháng 10/2026');
    expect(legacyFilterLabel('', 'Toán')).toBe('Toán');
    expect(legacyFilterLabel('', null)).toBe('');
  });

  it('ô lọc tháng giữ giá trị ngày 1 của tháng, nhãn «Tháng mm/yyyy»', () => {
    expect(legacyMonthOptions(['2026-10-01'])).toEqual([
      { value: '2026-10-01', label: 'Tháng 10/2026' },
    ]);
  });
});
