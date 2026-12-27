// Mig 1098 (Q-192): dấu «Cần kiểm giờ» ở danh sách Ghi danh: chữ dòng file cũ và lọc nhanh gửi lên máy chủ.
import { describe, expect, it } from 'vitest';
import { buildEnrollFilters, EMPTY_ENROLL_STATE, HOURS_CHECK_QUICK_VALUE } from './enrollFilters';
import { closedFileHoursText, fileHoursText } from './enrollLogic';

describe('Q-192 Cần kiểm giờ', () => {
  it('dòng file cũ: âm ghi «âm N giờ», trống ghi «file không ghi giờ»', () => {
    expect(fileHoursText(-6)).toBe('File cũ: âm 6 giờ');
    expect(fileHoursText(null)).toBe('File cũ: file không ghi giờ');
    expect(fileHoursText(12.5)).toBe('File cũ: còn 12,5 giờ');
  });
  it('chip «Cần kiểm giờ» gửi hours_check = true; không bấm thì không gửi', () => {
    const on = buildEnrollFilters(
      { ...EMPTY_ENROLL_STATE, quick: { hcheck: [HOURS_CHECK_QUICK_VALUE] } },
      [],
    );
    expect(on.hours_check).toBe(true);
    expect(buildEnrollFilters(EMPTY_ENROLL_STATE, []).hours_check).toBeUndefined();
  });
  it('mig 1125: Dừng, Hoàn thành mà file còn giờ hiện đúng dòng «File cũ: còn N giờ»; đã có khối kiểm giờ thì không lặp', () => {
    expect(closedFileHoursText(92, false)).toBe('File cũ: còn 92 giờ');
    expect(closedFileHoursText(92, true)).toBeNull();
    expect(closedFileHoursText(null, false)).toBeNull();
    expect(closedFileHoursText(undefined, false)).toBeNull();
  });
});
