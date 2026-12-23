import { render } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { DeadlineCell } from './ScheduleList';
import type { MySession } from './todayLogic';

describe('cột Hạn hoàn tất: buổi đã đóng dấu trễ', () => {
  it('ghi số giờ kiểu Việt, không để «164.2h» của máy chủ', () => {
    const session = {
      deadline_at: '2026-12-01T00:00:00Z',
      fields: { deadline: { code: 'TRE_HAN', text: 'Trễ hạn 164.2h', tone: 'danger' } },
    } as unknown as MySession;
    const { container } = render(<DeadlineCell session={session} />);
    expect(container.textContent).toBe('Trễ hạn 164,2 giờ');
  });
});
