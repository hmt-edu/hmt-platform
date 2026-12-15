import { render, screen, within } from '@testing-library/react';
import { MemoryRouter } from 'react-router';
import { describe, expect, it, vi } from 'vitest';
import { ClassHomeworkTab } from './ClassHomeworkTab';

vi.mock('../../lib/db', async (orig) => ({
  ...(await orig<typeof import('../../lib/db')>()),
  useDb: () => ({}),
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
        <ClassHomeworkTab classId="c" />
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
    // Artifact: bảng là khối cuối, không có «Học sinh cần chú ý» và không có dòng «Hiển thị n buổi».
    expect(screen.queryByText('Học sinh cần chú ý')).toBeNull();
    expect(screen.queryByText(/^Hiển thị/)).toBeNull();
  });
});
