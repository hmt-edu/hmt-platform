import { render, screen } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { ClassInfo } from './ClassHeader';
import { classBadge, type ClassOverview } from './classOverviewLogic';

const overview = (extra: Partial<ClassOverview['class']>): ClassOverview => ({
  class: {
    id: 'c',
    code: 'LOP-GIA',
    total_sessions: 30,
    curriculum_ref: null,
    grade_name: 'Khối 9',
    branch_name: 'Cơ sở giả',
    subject_name: 'Toán',
    class_type_name: null,
    level_name: null,
    ...extra,
  },
  slots: [],
  students: [],
  sessions: [],
});

describe('GV2-05 khối Thông tin lớp', () => {
  it('có ngày khai giảng thì hiện; máy chủ chưa trả thì ẩn dòng', () => {
    const { unmount } = render(<ClassInfo overview={overview({ start_date: '2026-09-24' })} />);
    expect(screen.getByText('Khai giảng')).toBeTruthy();
    expect(screen.getByText('24/09/2026')).toBeTruthy();
    unmount();
    render(<ClassInfo overview={overview({})} />);
    expect(screen.queryByText('Khai giảng')).toBeNull();
  });
});

describe('classBadge (ô vuông đầu trang lớp, artifact «8A»)', () => {
  it('số khối + chữ phân lớp cuối mã; thiếu thì lùi dần', () => {
    expect(
      classBadge({
        grade_name: 'Khối 8',
        subject_name: 'Đại số',
        code: 'CS1-2627-DAI-K08-NC-A-001',
      }),
    ).toBe('8A');
    expect(classBadge({ grade_name: 'Khối 7', subject_name: 'Toán', code: 'TA-K07-GT-A' })).toBe(
      '7',
    );
    expect(classBadge({ grade_name: null, subject_name: 'toán' })).toBe('T');
  });
});
