// @vitest-environment jsdom
import { cleanup, render, screen } from '@testing-library/react';
import { afterEach, describe, expect, it } from 'vitest';
import { CalendarView } from './Calendar';

afterEach(cleanup);

describe('Lưới Lịch', () => {
  it('tuần không có lịch nào: vùng cuộn ngang vẫn tới được bằng bàn phím', () => {
    render(
      <CalendarView
        events={[]}
        kinds={[]}
        mode="week"
        modes={['week']}
        onModeChange={() => undefined}
        anchor={new Date(2026, 10, 28)}
        onAnchorChange={() => undefined}
        now={new Date(2026, 10, 28)}
        startHour={7}
        endHour={21}
        renderDetail={() => null}
      />,
    );
    expect(screen.getByRole('region', { name: 'Lưới lịch' }).getAttribute('tabindex')).toBe('0');
  });

  // Soi UX TS dòng 49: lịch 30 phút cao 36px, dòng mã bị cắt nửa. Ô thấp thì dòng phụ chỉ còn cho trình đọc màn hình và chú thích rê chuột.
  it('ô 30 phút ẩn dòng phụ (rê chuột thấy đủ); ô 2 giờ vẫn hiện dòng phụ', () => {
    // Giờ Việt Nam (UTC+7) cố định, không phụ thuộc múi giờ máy chạy kiểm thử (CI chạy UTC).
    const day = (h: number, m = 0) => new Date(Date.UTC(2026, 11, 22, h - 7, m)); // allow-number: lệch múi giờ Việt Nam
    render(
      <CalendarView
        events={[
          {
            id: 'a',
            title: 'Gọi điện',
            start: day(8),
            end: day(8, 30),
            kind: 'call',
            subtitle: 'CO000001',
          },
          {
            id: 'b',
            title: 'Test Toán',
            start: day(10),
            end: day(12),
            kind: 'call',
            subtitle: 'PKT000001',
          },
        ]}
        kinds={[]}
        mode="week"
        modes={['week']}
        onModeChange={() => undefined}
        anchor={new Date(2026, 11, 22)}
        onAnchorChange={() => undefined}
        now={new Date(2026, 11, 22)}
        startHour={7}
        endHour={21}
        renderDetail={() => null}
      />,
    );
    const short = screen.getByText('CO000001');
    expect(short.className).toContain('sr-only');
    expect(short.closest('button')?.getAttribute('title')).toBe(
      'Gọi điện · 08:00–08:30 · CO000001',
    );
    const long = screen.getByText('PKT000001');
    expect(long.className).not.toContain('sr-only');
    expect(long.closest('button')?.getAttribute('title')).toBeNull();
  });
});
