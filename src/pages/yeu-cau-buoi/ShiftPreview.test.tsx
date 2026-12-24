// BUOI-08 Xem trước dời nhãn bài (Soi UX Đào tạo dòng 155): ngày trong bảng kèm thứ.
import { render, screen } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import { ShiftPreview } from './ShiftPreview';

vi.mock('../lop/useClassData', () => ({
  useClassRecord: () => ({
    data: {
      sessions: [
        {
          id: 's1',
          session_no: 19,
          session_date: '2027-01-01',
          start_time: '18:00:00',
          status_code: 'DA_CHOT',
        },
      ],
    },
  }),
}));

describe('ShiftPreview', () => {
  it('ngày buổi bị dời có thứ: «T6 01/01/2027»', () => {
    render(<ShiftPreview classId="c1" date="2026-12-31" start="08:00" />);
    expect(screen.getByText('T6 01/01/2027')).toBeTruthy();
  });
});
