import { render, screen } from '@testing-library/react';
import { MemoryRouter } from 'react-router';
import { describe, expect, it } from 'vitest';
import { ClassCards } from './ClassCards';
import type { MyClass } from './classesLogic';

const row: MyClass = {
  class_id: 'c1',
  class_code: 'CS5-X',
  subject_name: 'Toán',
  grade_name: 'Khối 8',
  branch_name: 'Cơ sở 5',
  slots: [{ weekday: 1, start_time: '18:00:00', end_time: '19:30:00' }],
  done_sessions: 2,
  total_sessions: 24,
  student_count: 8,
  attendance: { present: 0, total: 0, rate: null },
  my_role: 'TRO_GIANG',
  state: 'DANG_HOC',
};

describe('GV2-05: thẻ lớp trên điện thoại', () => {
  it('cả thẻ là một liên kết tới lớp, đủ trạng thái, vai, buổi, sĩ số, chuyên cần, lịch', () => {
    render(
      <MemoryRouter>
        <ClassCards rows={[row]} />
      </MemoryRouter>,
    );
    const link = screen.getByRole('link');
    expect(link.getAttribute('href')).toBe('/gv/lop/c1');
    for (const text of ['Toán · Khối 8', 'Đang học', 'Trợ giảng', '2/24', '8 em', '—', 'T2 18:00'])
      expect(link.textContent).toContain(text);
  });

  it('dạng thẻ laptop: có mã lớp, nút «Vào lớp» (lớp đang học) hoặc «Xem chi tiết» (lớp khác)', () => {
    render(
      <MemoryRouter>
        <ClassCards grid rows={[row, { ...row, class_id: 'c2', state: 'TAM_NGHI' }]} />
      </MemoryRouter>,
    );
    const links = screen.getAllByRole('link');
    expect(links[0]?.textContent).toContain('Vào lớp');
    expect(links[0]?.textContent).toContain('CS5-X');
    expect(links[1]?.textContent).toContain('Xem chi tiết');
    expect(links[0]?.textContent).toContain('8 học sinh');
    expect(links[0]?.textContent).toContain('Trợ giảng');
  });
});
