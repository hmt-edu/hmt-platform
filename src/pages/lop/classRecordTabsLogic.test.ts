import { describe, expect, it } from 'vitest';
import type { SessionRow } from '../buoi/sessionTypes';
import type { ClassStudentRow } from './classStudents';
import { expiringCount, isExpiring, presentText } from './classRecordTabsLogic';

const session = (status: string, progress: SessionRow['progress']): SessionRow =>
  ({ id: 's', status_code: status, progress }) as SessionRow;

describe('Bản ghi lớp, tab Học sinh và Buổi học (khung SOI2_LOP02)', () => {
  it('nhãn tab Học sinh đếm em có giờ còn dưới ngưỡng của cơ sở', () => {
    const studying = { enrollment_status: 'DANG_HOC', end_date: null };
    const rows = [
      { ...studying, below_threshold: true },
      { ...studying, below_threshold: false },
      { ...studying, enrollment_status: 'DA_XEP_LOP', below_threshold: true },
      { enrollment_status: 'BAO_LUU', end_date: null, below_threshold: true },
      studying,
    ] as ClassStudentRow[];
    expect(expiringCount(rows)).toBe(2);
    expect(expiringCount(undefined)).toBe(0);
  });

  // Tester 15:39 25/12: em Bảo lưu 0 giờ hiện «Sắp hết giờ», phải hiện Bảo lưu.
  it('em Bảo lưu, đã rời lớp hay ghi danh không còn học: không phải «Sắp hết giờ» dù giờ còn dưới ngưỡng', () => {
    const low = { below_threshold: true, end_date: null };
    expect(isExpiring({ ...low, enrollment_status: 'DANG_HOC' })).toBe(true);
    expect(isExpiring({ ...low, enrollment_status: 'BAO_LUU' })).toBe(false);
    expect(isExpiring({ ...low, enrollment_status: 'DUNG' })).toBe(false);
    expect(isExpiring({ ...low, enrollment_status: 'DANG_HOC', end_date: '2026-12-20' })).toBe(
      false,
    );
    expect(
      isExpiring({ below_threshold: false, end_date: null, enrollment_status: 'DANG_HOC' }),
    ).toBe(false);
  });

  it('«Có mặt» chỉ ghi ở buổi Done: số em có mặt / sĩ số; buổi khác để trắng', () => {
    expect(presentText(session('DONE', { review_total: 14, attendance_total: 15 }))).toBe('14/15');
    expect(presentText(session('DA_CHOT', { review_total: 3, attendance_total: 15 }))).toBe('');
    expect(presentText(session('DONE', null))).toBe('');
  });
});
