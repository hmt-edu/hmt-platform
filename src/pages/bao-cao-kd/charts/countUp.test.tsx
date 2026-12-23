// Soi UX báo cáo dòng 11 (BC-02): đổi cơ sở thì thẻ KPI không đếm lại từ 0 (thẻ chạy qua nhiều số tạm); lần đầu vẫn đếm như bản mẫu.
import { act, render, screen } from '@testing-library/react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { CountUp } from './parts';
import { LoadingCard } from '../ReportState';

const fmt = (x: number) => `${Math.round(x)} tr`;

describe('CountUp: chỉ đếm lần đầu', () => {
  beforeEach(() => vi.useFakeTimers());
  afterEach(() => vi.useRealTimers());

  it('lần đầu đếm từ 0; gắn lại với số mới (sau khung xương) thì hiện ngay số mới', () => {
    const first = render(<CountUp v={16} fmt={fmt} run onceKey="Doanh số thử" />);
    expect(screen.getByText('0 tr')).toBeTruthy();
    act(() => {
      vi.advanceTimersByTime(1000);
    });
    expect(screen.getByText('16 tr')).toBeTruthy();
    first.unmount();
    render(<CountUp v={9} fmt={fmt} run onceKey="Doanh số thử" />);
    expect(screen.getByText('9 tr')).toBeTruthy();
  });

  it('số đổi khi đã đếm xong thì hiện ngay, không đếm lại', () => {
    const view = render(<CountUp v={5} fmt={fmt} run onceKey="HS mới thử" />);
    act(() => {
      vi.advanceTimersByTime(1000);
    });
    view.rerender(<CountUp v={2} fmt={fmt} run onceKey="HS mới thử" />);
    expect(screen.getByText('2 tr')).toBeTruthy();
  });
});

describe('khung xương khi đang tải', () => {
  it('có vai trò status và chữ «Đang tải số liệu…» cho trình đọc màn hình', () => {
    render(<LoadingCard />);
    expect(screen.getByRole('status').textContent).toContain('Đang tải số liệu…');
  });
});
