import { render, screen, within } from '@testing-library/react';
import { MemoryRouter } from 'react-router';
import { describe, expect, it, vi } from 'vitest';
import { ClassHomeworkTab } from './ClassHomeworkTab';

vi.mock('../../lib/db', async (orig) => ({
  ...(await orig<typeof import('../../lib/db')>()),
  useDb: () => ({}),
}));

vi.mock('./useClassStudentStats', () => ({
  useClassStudentStats: () => ({
    isError: false,
    isPending: false,
    data: {
      rows: [
        {
          student_id: 'a',
          attendance: { present: 1, total: 1, rate: 100 },
          homework: { required: 4, done: 2, rate: 50, avg_score: null },
          review_avg: null,
          trend: null,
          trend_diff: null,
          attention: [{ code: 'BO_BTVN', text: 'Không làm BTVN 2 lần' }],
        },
      ],
    },
  }),
}));

const row = (id: string, no: number, state: string, extra: object = {}) => ({
  session_id: id,
  session_no: no,
  session_date: '2026-12-09',
  type_code: 'HOC',
  homework_mode: 'GIAO',
  homework_text: `Bài ${no}`,
  submitted: 9,
  total: 10,
  avg_score: 8.3,
  state,
  ...extra,
});

vi.mock('@tanstack/react-query', () => ({
  useQuery: () => ({
    isError: false,
    isPending: false,
    data: {
      summary: { completion_rate: 88, avg_score: 8.1, sessions_ungraded: 1, max_score: 10 },
      total: 3,
      rows: [
        row('s3', 16, 'CHO_BUOI_SAU', { submitted: 0, avg_score: null }),
        row('s2', 15, 'CHUA_CHAM_XONG'),
        row('s1', 14, 'DA_CHAM'),
      ],
    },
  }),
}));

describe('GV11 tab BTVN theo buổi', () => {
  it('ba ô số lấy từ máy chủ; mỗi buổi một dòng; chỉ buổi chưa chấm xong có «Chấm bài»; chờ buổi sau không có số nộp', () => {
    render(
      <MemoryRouter>
        <ClassHomeworkTab classId="c" students={[{ student_id: 'a', full_name: 'Em Một' }]} />
      </MemoryRouter>,
    );
    expect(screen.getByText('88%')).toBeTruthy();
    expect(screen.getByText('1 buổi')).toBeTruthy();
    const table = within(screen.getByRole('table', { name: 'BTVN theo buổi' }));
    expect(table.getByText('Chờ buổi sau')).toBeTruthy();
    expect(table.getByText('Chưa chấm xong')).toBeTruthy();
    expect(table.getByText('Đã chấm')).toBeTruthy();
    expect(table.getAllByText('9 / 10')).toHaveLength(2);
    expect(table.getAllByRole('link', { name: /^Chấm bài/ })).toHaveLength(1);
    expect(screen.getByText('Hiển thị 3 buổi')).toBeTruthy();
    // Khối «Học sinh cần chú ý» vẫn dùng dữ liệu theo học sinh.
    expect(screen.getByText('Không làm BTVN 2 lần')).toBeTruthy();
  });
});
