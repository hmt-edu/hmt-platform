import { fireEvent, render, screen, within } from '@testing-library/react';
import { MemoryRouter } from 'react-router';
import { describe, expect, it, vi } from 'vitest';
import { HomeworkTab } from './StudentHomeworkTab';
import { ReviewTab } from './StudentReviewTab';
import type { DashboardSession } from './studentDashboardData';
import type { ProfileSession } from './studentProfileLogic';

vi.mock('./useHomeworkScale', () => ({ useHomeworkScale: () => ({ max: 10, step: 0.5 }) }));

// Dữ liệu giả lớp Toán.
const profile = (n: number, exported: boolean): ProfileSession => ({
  session_id: `s${n}`,
  session_no: n,
  session_date: `2026-11-0${n}`,
  status_code: 'DONE',
  attendance_code: 'CO_MAT',
  attendance_name: 'Có mặt',
  criteria: [{ name: 'Tập trung', state: 'DA_DANH_GIA', score: 4 }],
  exported_at: exported ? '2026-11-02T10:00:00Z' : null,
  parent_message: exported ? 'Rút gọn phân thức tốt.' : null,
  homework: null,
});

const series = (n: number, status: string, name: string): DashboardSession => ({
  session_id: `s${n}`,
  session_no: n,
  session_date: `2026-11-0${n}`,
  attendance_code: 'CO_MAT',
  attendance_name: 'Có mặt',
  class_attendance: null,
  groups: { own: {}, class: {} },
  homework: { status_code: status, status_name: name, score: null, class_avg: 3.5 },
});

describe('tab Nhận xét', () => {
  it('có bảng điểm tiêu chí; lời nhận xét chỉ hiện ở buổi đã xuất phiếu', () => {
    render(
      <MemoryRouter>
        <ReviewTab
          sessions={[profile(2, false), profile(1, true)]}
          criteria={[
            { group_code: 'THAI_DO', name: 'Tập trung', sort_order: 1, own_avg: 4, class_avg: 3 },
          ]}
          series={[]}
          average={4}
        />
      </MemoryRouter>,
    );
    expect(screen.getByRole('table', { name: 'Điểm tiêu chí theo buổi' })?.textContent).toContain(
      'Điểm TB buổi',
    );
    const rows = within(screen.getByRole('list', { name: 'Nhận xét theo buổi' })).getAllByRole(
      'listitem',
    );
    expect(rows[0]?.textContent).toContain('Chưa xuất phiếu.');
    expect(rows[1]?.textContent).toContain('Rút gọn phân thức tốt.');
  });

  it('chưa có điểm thì báo trạng thái rỗng', () => {
    render(<ReviewTab sessions={[]} criteria={[]} series={[]} average={null} />);
    expect(screen.getByRole('heading', { name: 'Chưa có điểm nhận xét' })).toBeTruthy();
  });
});

describe('tab BTVN', () => {
  it('lọc «Không làm» chỉ còn buổi không làm, ghi ✕', () => {
    render(
      <HomeworkTab
        stats={{
          own: null,
          class: {
            attendance: { present: 0, total: 0, rate: null },
            homework: { required: 2, done: 1, rate: 50, avg_score: 3.5 },
            review_avg: null,
          },
        }}
        sessions={[series(1, 'KHONG_LAM', 'Không làm'), series(2, 'DA_CHAM', 'Đã chấm')]}
      />,
    );
    fireEvent.click(screen.getByRole('button', { name: 'Không làm' }));
    const table = screen.getByRole('table', { name: 'Chi tiết từng buổi' });
    expect(table?.textContent).toContain('Buổi 1');
    expect(table?.textContent).toContain('✕');
    expect(table?.textContent).not.toContain('Buổi 2');
  });
});
