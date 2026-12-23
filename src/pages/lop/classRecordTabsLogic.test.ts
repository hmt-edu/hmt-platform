import { describe, expect, it } from 'vitest';
import type { SessionRow } from '../buoi/sessionTypes';
import type { ClassStudentRow } from './classStudents';
import { expiringCount, presentText } from './classRecordTabsLogic';

const session = (status: string, progress: SessionRow['progress']): SessionRow =>
  ({ id: 's', status_code: status, progress }) as SessionRow;

describe('Bản ghi lớp, tab Học sinh và Buổi học (khung SOI2_LOP02)', () => {
  it('nhãn tab Học sinh đếm em có giờ còn dưới ngưỡng của cơ sở', () => {
    const rows = [
      { below_threshold: true },
      { below_threshold: false },
      { below_threshold: true },
      {},
    ] as ClassStudentRow[];
    expect(expiringCount(rows)).toBe(2);
    expect(expiringCount(undefined)).toBe(0);
  });

  it('«Có mặt» chỉ ghi ở buổi Done: số em có mặt / sĩ số; buổi khác để trắng', () => {
    expect(presentText(session('DONE', { review_total: 14, attendance_total: 15 }))).toBe('14/15');
    expect(presentText(session('DA_CHOT', { review_total: 3, attendance_total: 15 }))).toBe('');
    expect(presentText(session('DONE', null))).toBe('');
  });
});
