import { describe, expect, it } from 'vitest';
import {
  legacyFilterLabel,
  legacyMonthOptions,
  legacySinceLabel,
  legacyStateLabel,
  legacyStateTone,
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

  it('màu cột Điểm danh: Có mặt xanh, nghỉ không phép (mig 1108) đỏ, nghỉ khác vàng, ký hiệu khác xám', () => {
    expect(legacyStateTone({ state: 'CO_MAT', unexcused: false })).toBe('success');
    expect(legacyStateTone({ state: 'NGHI', unexcused: true })).toBe('danger');
    expect(legacyStateTone({ state: 'NGHI', unexcused: false })).toBe('warning');
    expect(legacyStateTone({ state: null, unexcused: false })).toBe('neutral');
  });

  it('nhãn dòng tổng theo lọc chỉ ghi tháng (tên môn đứng cạnh nhóm Lớp riêng); chỉ lọc môn thì «Đang lọc»; không lọc thì rỗng', () => {
    expect(legacyFilterLabel('2026-10-01', 'Toán')).toBe('Tháng 10/2026');
    expect(legacyFilterLabel('2026-10-01', null)).toBe('Tháng 10/2026');
    expect(legacyFilterLabel('', 'Toán')).toBe('Đang lọc');
    expect(legacyFilterLabel('', null)).toBe('');
  });

  it('ô lọc tháng giữ giá trị ngày 1 của tháng, nhãn «Tháng mm/yyyy»', () => {
    expect(legacyMonthOptions(['2026-10-01'])).toEqual([
      { value: '2026-10-01', label: 'Tháng 10/2026' },
    ]);
  });
});
