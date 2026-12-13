import { render, screen } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { ClassStats } from './ClassStats';
import { classStats, type ClassListRow } from './classesList';

const row = (over: Partial<ClassListRow>): ClassListRow =>
  ({
    class_id: 'c',
    class_code: 'X',
    student_count: 10,
    attendance: { present: 9, total: 10, rate: 90 },
    state: 'DANG_HOC',
    ...over,
  }) as ClassListRow;

describe('GV10: ba thẻ số của Lớp của tôi', () => {
  it('chuyên cần cộng theo buổi điểm danh của mọi lớp, không lấy trung bình các tỷ lệ', () => {
    const stats = classStats([
      row({ attendance: { present: 9, total: 10, rate: 90 } }),
      row({ attendance: { present: 10, total: 30, rate: 33 }, state: 'CHUA_KHAI_GIANG' }),
    ]);
    expect(stats).toEqual({ active: 1, attendance: 48, students: 20, classes: 2 });
  });

  it('chưa có buổi điểm danh thì «—»; hiện đủ ba nhóm số', () => {
    render(
      <ClassStats
        stats={classStats([row({ attendance: { present: 0, total: 0, rate: null } })])}
      />,
    );
    expect(screen.getByRole('group', { name: 'Chuyên cần trung bình' }).textContent).toContain('—');
    expect(screen.getByRole('group', { name: 'Tổng sĩ số các lớp' }).textContent).toContain(
      '10 em',
    );
    expect(screen.getByRole('group', { name: 'Lớp đang dạy' }).textContent).toContain('1');
  });
});
