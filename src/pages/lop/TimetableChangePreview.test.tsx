import { render, screen } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { TimetableChangePreview } from './TimetableChangePreview';
import { dayText, previewSummary, type TimetablePreview } from './timetablePreview';

const p: TimetablePreview = {
  apply_from: '2027-01-04',
  replaced: 2,
  created: 2,
  before: [
    {
      session_no: 2,
      session_date: '2027-01-04',
      start_time: '18:00:00',
      end_time: '19:30:00',
      teacher_name: 'Cô An',
    },
  ],
  after: [
    {
      session_date: '2027-01-06',
      start_time: '18:00:00',
      end_time: '19:30:00',
      teacher_name: null,
    },
  ],
};

describe('Xem trước đổi Time Table (Soi UX Đào tạo dòng 118, mig 1041)', () => {
  it('ngày có thứ', () => {
    expect(dayText('2027-01-04')).toBe('Thứ 2 04/01/2027');
    expect(dayText('2027-01-10')).toBe('Chủ nhật 10/01/2027');
  });
  it('câu tóm tắt có số buổi sinh mới, không còn «sinh mới 0»', () => {
    expect(previewSummary(p)).toBe(
      'Từ Thứ 2 04/01/2027: thay 2 buổi chưa diễn ra, sinh 2 buổi theo Time Table mới. Buổi trước ngày này giữ nguyên.',
    );
  });
  it('hiện hai bảng buổi bị thay, buổi sẽ sinh; giáo viên trống ghi Chưa phân công', () => {
    render(<TimetableChangePreview preview={p} />);
    expect(screen.getByText('Buổi bị thay (2)')).toBeTruthy();
    expect(screen.getByText('Buổi sẽ sinh (2)')).toBeTruthy();
    expect(screen.getByText('Thứ 4 06/01/2027')).toBeTruthy();
    expect(screen.getByText('Chưa phân công')).toBeTruthy();
  });
});
