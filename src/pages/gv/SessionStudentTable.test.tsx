import { fireEvent, render, screen, within } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import type { AttendanceStudent } from './attendanceLogic';
import { SessionStudentTable } from './SessionStudentTable';

const statuses = [
  { code: 'CO_MAT', name: 'Có mặt' },
  { code: 'DI_MUON', name: 'Đi muộn' },
  { code: 'VANG_CO_PHEP', name: 'Vắng có phép' },
  { code: 'VANG_KHONG_PHEP', name: 'Vắng không phép' },
];

function student(name: string, extra: Partial<AttendanceStudent> = {}): AttendanceStudent {
  return {
    student_id: name,
    student_code: name,
    full_name: name,
    is_trial: false,
    teacher_status_code: null,
    teacher_marked_at: null,
    ops_status_code: null,
    has_review: false,
    ...extra,
  };
}

const row = (name: string) =>
  screen.getByRole('radiogroup', { name: `Trạng thái của ${name}` }).closest('li') as HTMLElement;

describe('SessionStudentTable', () => {
  it('chỉ ghi «Lệch» ở dòng vận hành khác giáo viên, tính cả ô đang nháp (R-DD-05)', () => {
    render(
      <SessionStudentTable
        students={[
          student('Em A', { ops_status_code: 'CO_MAT', teacher_status_code: 'CO_MAT' }),
          student('Em B', { ops_status_code: 'CO_MAT' }),
          student('Em C', { ops_status_code: null }),
        ]}
        statuses={statuses}
        draft={{ 'Em B': 'VANG_KHONG_PHEP' }}
        onChoose={vi.fn()}
      />,
    );
    expect(within(row('Em A')).queryByText('Lệch')).toBeNull();
    expect(within(row('Em A')).getByText('Vận hành: Có mặt')).toBeTruthy();
    expect(within(row('Em B')).getByText('Lệch')).toBeTruthy();
    expect(within(row('Em C')).getByText('Vận hành chưa ghi')).toBeTruthy();
  });

  it('không em nào lệch thì không có cột Vận hành; chú giải gập sau nút «?» (B6)', () => {
    render(
      <SessionStudentTable
        students={[student('Em A', { ops_status_code: 'CO_MAT', teacher_status_code: 'CO_MAT' })]}
        statuses={statuses}
        draft={{}}
        onChoose={vi.fn()}
      />,
    );
    expect(within(row('Em A')).queryByText('Vận hành: Có mặt')).toBeNull();
    expect(screen.queryByText('Vận hành')).toBeNull();
    const help = screen.getByRole('button', { name: 'Chú giải điểm danh' });
    expect(help.getAttribute('aria-expanded')).toBe('false');
    expect(screen.getByText('Chú giải').closest('p')?.hidden).toBe(true);
    fireEvent.click(help);
    expect(screen.getByText('Chú giải').closest('p')?.hidden).toBe(false);
  });

  it('báo đúng em và trạng thái khi bấm; học thử có nhãn', () => {
    const onChoose = vi.fn();
    const trial = student('Em A', { is_trial: true });
    render(
      <SessionStudentTable students={[trial]} statuses={statuses} draft={{}} onChoose={onChoose} />,
    );
    expect(within(row('Em A')).getByText('Học thử')).toBeTruthy();
    fireEvent.click(screen.getByRole('radio', { name: 'Đi muộn' }));
    expect(onChoose).toHaveBeenCalledWith(trial, 'DI_MUON');
  });
});
