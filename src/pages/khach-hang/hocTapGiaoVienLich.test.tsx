// Tester 15:39 25/12: hồ sơ học sinh, tab Học tập, cột Giáo viên, Lịch học, Ngày bắt đầu luôn «—» kể cả lớp đang chạy.
// Mig 1111 trả giáo viên, lịch của lớp đang xếp; Ngày bắt đầu lấy ngày vào lớp (class_start_date). Kiểm ô của từng cột.
import { render, screen } from '@testing-library/react';
import { MemoryRouter } from 'react-router';
import { describe, expect, it } from 'vitest';
import type { EnrollmentRow } from '../ghi-danh/enrollTypes';
import type { StudentRow } from './custTypes';
import { buildStudentConfig } from './custConfig';
import { STUDY_COLUMNS } from './studyColumns';

const row = (over: Partial<EnrollmentRow>): EnrollmentRow =>
  ({
    id: 'e1',
    code: 'GD-CS9-0001',
    class_id: 'c1',
    class_code: 'CS9-2627-TOAN-K09-CB-A-001',
    granted_hours: 30,
    used_hours: 6,
    remaining_hours: 24,
    status_code: 'DANG_HOC',
    status_name: 'Đang học',
    ...over,
  }) as EnrollmentRow;

const cell = (key: string, r: EnrollmentRow) => {
  const col = STUDY_COLUMNS.find((c) => c.key === key);
  if (!col) throw new Error(`Không có cột ${key}`);
  return render(<MemoryRouter>{col.cell(r)}</MemoryRouter>);
};

describe('tab Học tập: Giáo viên, Lịch học, Ngày bắt đầu của lớp đang xếp', () => {
  it('lớp đang chạy: hiện tên giáo viên, từng khung giờ, ngày vào lớp', () => {
    const r = row({
      class_teacher_names: 'Cô Lan (giả)',
      class_schedule: [
        { weekday: 4, start_time: '18:00:00', end_time: '19:30:00', room_name: 'P1' },
        { weekday: 2, start_time: '18:00:00', end_time: '19:30:00', room_name: null },
      ],
      class_start_date: '2026-09-07',
    });
    cell('teacher', r);
    expect(screen.getByText('Cô Lan (giả)')).toBeTruthy();
    const { container } = cell('schedule', r);
    const lines = [...container.querySelectorAll('span.tabular')].map((s) => s.textContent);
    expect(lines).toHaveLength(2);
    expect(lines[0]).toContain('18:00–19:30');
    cell('start', r);
    expect(screen.getByText('07/09/2026')).toBeTruthy();
  });

  it('chưa xếp lớp hay đã rời lớp: ô trống, không «—»', () => {
    const r = row({ class_id: null, class_code: null });
    expect(cell('teacher', r).container.textContent).toBe('');
    expect(cell('schedule', r).container.textContent).toBe('');
    expect(cell('start', r).container.textContent).toBe('');
  });
});

describe('khổ 1280 (thư Chat 17:56 25/12): cột Lớp không gãy mã, mã cũ dài cắt ba chấm', () => {
  it('cột Lớp có độ rộng tối thiểu và mã lớp nằm trong ô không xuống dòng', () => {
    const col = STUDY_COLUMNS.find((c) => c.key === 'class');
    expect(col?.className).toContain('min-w-');
    const r = row({
      class_info: {
        subject_code: 'TOAN',
        subject_name: 'Toán',
        grade_code: 'K09',
        class_type_name: null,
        private_type_name: null,
        level_name: 'Cơ bản',
      },
    });
    cell('class', r);
    const code = screen.getByText('CS9-2627-TOAN-K09-CB-A-001');
    expect(code.closest('.whitespace-nowrap')).not.toBeNull();
  });

  it('cột Mã danh sách học sinh (Quản trị): mã cũ cắt ba chấm, rê chuột thấy đủ', () => {
    const ref = '0900000000|nguyen van a|2015-01-01';
    const col = buildStudentConfig([], [], true).columns.find((c) => c.key === 'code');
    const r = { code: 'HS000001', legacy_ref: ref } as StudentRow;
    render(<MemoryRouter>{col?.render(r)}</MemoryRouter>);
    const el = screen.getByText(ref);
    expect(el.className).toContain('truncate');
    expect(el.getAttribute('title')).toBe(ref);
  });
});
