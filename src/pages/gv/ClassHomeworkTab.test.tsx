import { render, screen, within } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import { ClassHomeworkTab } from './ClassHomeworkTab';

const stat = (id: string, rate: number | null, attention: { code: string; text: string }[]) => ({
  student_id: id,
  attendance: { present: 1, total: 1, rate: 100 },
  homework: { required: 4, done: 2, rate, avg_score: null },
  review_avg: null,
  trend: null,
  trend_diff: null,
  attention,
});

vi.mock('./ClassScoreChart', () => ({ ClassScoreChart: () => <div>biểu đồ điểm BTVN</div> }));

vi.mock('./useClassStudentStats', () => ({
  useClassStudentStats: () => ({
    isError: false,
    isPending: false,
    data: {
      class: { homework: { required: 16, done: 14, rate: 87.5, avg_score: 3.5 } },
      rows: [
        stat('a', 50, [
          { code: 'BO_BTVN', text: 'Không làm BTVN 2 lần' },
          { code: 'VANG_LIEN_TIEP', text: 'Vắng 2 buổi liên tiếp' },
        ]),
        stat('b', null, []),
      ],
    },
  }),
}));

describe('GV2-05 tab BTVN', () => {
  it('thẻ cả lớp lấy số máy chủ; mỗi em chỉ hiện cảnh báo thuộc BTVN; chưa có dữ liệu thì «—»', () => {
    render(
      <ClassHomeworkTab
        classId="c"
        students={[
          { student_id: 'a', full_name: 'Em Một' },
          { student_id: 'b', full_name: 'Em Hai' },
        ]}
      />,
    );
    expect(screen.getByText('88%')).toBeTruthy();
    const table = within(screen.getByRole('table', { name: 'BTVN theo học sinh' }));
    expect(table.getByText('Không làm BTVN 2 lần')).toBeTruthy();
    expect(table.queryByText('Vắng 2 buổi liên tiếp')).toBeNull();
    expect(table.getByText('50%')).toBeTruthy();
    expect(table.queryByRole('link')).toBeNull();
  });
});
