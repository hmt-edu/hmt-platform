// Soi UX 22/12 (TS-L8 dòng 45): tạo hẹn 08:00 lúc 14:10 không báo gì, lịch hiện «Quá hạn» ngay. Tester 1ac9e027: cần bài tái hiện.
import { fireEvent, render, screen } from '@testing-library/react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';

vi.mock('../../nav/AccessContext', () => ({ useAccess: () => ({ can: () => false }) }));
vi.mock('../../lib/auth/authContext', () => ({ useAuth: () => ({ claims: { userId: 'u1' } }) }));
vi.mock('../assign/useAssignableStaff', () => ({ useAssignableStaff: () => ({ data: [] }) }));

import { AppointmentDialog } from './AppointmentDialog';

const PAST = 'Giờ này đã qua: lịch hẹn sẽ hiện Quá hạn ngay.';

describe('hộp Tạo lịch hẹn: báo giờ đã qua', () => {
  beforeEach(() => {
    vi.useFakeTimers({ toFake: ['Date'] });
    vi.setSystemTime(new Date('2026-12-23T07:10:00Z')); // 14:10 giờ Việt Nam
  });
  afterEach(() => vi.useRealTimers());

  it('chọn Hôm nay 08:00 lúc 14:10 thì báo «Giờ này đã qua»; đổi sang Ngày mai thì hết báo', () => {
    render(
      <AppointmentDialog
        open
        onOpenChange={() => {}}
        target={{ label: 'LD000001 · Phụ huynh giả', branchId: 'b1' }}
        activityOptions={[{ value: 'CALL', label: 'Gọi điện' }]}
        onCreate={() => Promise.resolve()}
        onReschedule={() => Promise.resolve()}
      />,
    );
    fireEvent.click(screen.getByRole('button', { name: 'Hôm nay' }));
    fireEvent.click(screen.getByRole('button', { name: '08:00' }));
    expect(screen.getByText(PAST, { exact: false })).toBeTruthy();
    fireEvent.click(screen.getByRole('button', { name: 'Ngày mai' }));
    expect(screen.queryByText(PAST, { exact: false })).toBeNull();
  });
});
