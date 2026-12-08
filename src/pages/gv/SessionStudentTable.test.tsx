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

  it('không em nào lệch thì không có cột Vận hành; không còn nút «?» và chú giải (anh Trường 08/12 23:21)', () => {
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
    expect(screen.queryByRole('button', { name: 'Chú giải điểm danh' })).toBeNull();
    expect(screen.queryByText('Chú giải')).toBeNull();
  });

  it('ô Nhận xét chính là nút: «Nhận xét» khi chưa chấm, «Đã nhận xét» khi xong; em vắng chỉ là chữ', () => {
    const onOpen = vi.fn();
    const summaries = {
      a: { text: 'Chưa nhận xét', note: null, tone: 'none', action: 'Nhận xét' },
      b: { text: 'Đủ 2/2', note: null, tone: 'done', action: 'Sửa' },
      c: { text: 'Không cần', note: null, tone: 'none', action: null },
    } as const;
    render(
      <SessionStudentTable
        students={[
          student('Em A', { student_id: 'a' }),
          student('Em B', { student_id: 'b' }),
          student('Em C', { student_id: 'c' }),
        ]}
        statuses={statuses}
        draft={{}}
        onChoose={vi.fn()}
        review={{
          summaryOf: (id) => summaries[id as 'a' | 'b' | 'c'],
          onOpen,
          exportCell: (id, name) => <button type="button">{`Xuất ${name} ${id}`}</button>,
        }}
      />,
    );
    expect(screen.queryByText('Chưa nhận xét')).toBeNull();
    fireEvent.click(screen.getByRole('button', { name: 'Nhận xét: Em A' }));
    expect(onOpen).toHaveBeenCalledWith('a');
    expect(screen.getByRole('button', { name: 'Đã nhận xét: Em B' })).toBeTruthy();
    expect(within(row('Em C')).queryByRole('button', { name: /Nhận xét/ })).toBeNull();
    expect(within(row('Em C')).getByText('Không cần')).toBeTruthy();
    // Cột «Xuất báo cáo» (Chat 08/12 23:50): mỗi em một ô của cột xuất.
    expect(within(row('Em B')).getByRole('button', { name: 'Xuất Em B b' })).toBeTruthy();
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
