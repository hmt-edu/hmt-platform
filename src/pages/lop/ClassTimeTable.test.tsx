import { render, screen } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { ClassTimeTable } from './ClassTimeTable';

const cells = {
  time: () => '',
  teacher: () => '',
  assistant: () => '',
  room: () => '',
  repeat: () => '',
  first: () => '',
};

describe('ClassTimeTable chỉ đọc (Soi UX Đào tạo vòng 2 dòng 141, 148)', () => {
  it('có khung giờ: một bảng gộp mọi thứ, không có thẻ thứ', () => {
    render(
      <ClassTimeTable
        rows={[{ weekday: 4 }, { weekday: 2 }]}
        day="2"
        onDayChange={() => {}}
        rowKey={(r) => String(r.weekday)}
        cells={cells}
      />,
    );
    expect(screen.getByText('Thứ 3')).toBeTruthy();
    expect(screen.getByText('Thứ 5')).toBeTruthy();
    expect(screen.queryByRole('tab')).toBeNull();
  });
  it('lớp chưa có khung giờ nào: một câu chung, không câu theo từng thứ', () => {
    render(
      <ClassTimeTable rows={[]} day="1" onDayChange={() => {}} rowKey={() => 'x'} cells={cells} />,
    );
    expect(screen.getByText('Lớp chưa có Time Table.')).toBeTruthy();
    expect(screen.queryByText(/không có khung giờ/)).toBeNull();
  });
  it('màn sửa (có nút thêm khung giờ) vẫn hiện các thẻ thứ', () => {
    render(
      <ClassTimeTable
        rows={[]}
        day="1"
        onDayChange={() => {}}
        rowKey={() => 'x'}
        cells={cells}
        footer={() => <button>Thêm</button>}
      />,
    );
    expect(screen.queryByText('Lớp chưa có Time Table.')).toBeNull();
    expect(screen.getByText(/Thứ 2 không có khung giờ/)).toBeTruthy();
  });
});
