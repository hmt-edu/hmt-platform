// Soi UX TS dòng 23: ô «Hẹn lần sau» ở hộp Hoàn thành lịch hẹn có chọn nhanh ngày, giờ như hộp Tạo lịch hẹn.
import { fireEvent, render, screen, waitFor } from '@testing-library/react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';

vi.mock('../../lib/db', () => ({
  errorOf: (e: unknown) => ({ message: String(e) }),
  useBoolSetting: () => false,
}));

import { CompleteAppointmentDialog, type CompleteArgs } from './CompleteAppointmentDialog';

describe('hộp Hoàn thành lịch hẹn: chọn nhanh Hẹn lần sau', () => {
  beforeEach(() => {
    vi.useFakeTimers({ toFake: ['Date'] });
    vi.setSystemTime(new Date('2026-12-23T07:10:00Z')); // 14:10 giờ Việt Nam
  });
  afterEach(() => vi.useRealTimers());

  it('bấm «Ngày mai» rồi «09:00» thì lịch kế tiếp là 09:00 ngày mai', async () => {
    const onComplete = vi.fn<(id: string, args: CompleteArgs) => Promise<void>>(() =>
      Promise.resolve(),
    );
    render(
      <CompleteAppointmentDialog
        open
        onOpenChange={() => {}}
        target={{
          id: 'a1',
          activityCode: 'MEET',
          isAutoReminder: false,
          label: 'Gặp trực tiếp',
          context: 'Cơ hội giả',
        }}
        resultOptions={[]}
        onComplete={onComplete}
      />,
    );
    expect(screen.getByRole('group', { name: 'Chọn nhanh ngày' })).toBeTruthy();
    fireEvent.click(screen.getByRole('button', { name: 'Ngày mai' }));
    fireEvent.click(screen.getByRole('button', { name: '09:00' }));
    expect(screen.getByRole('button', { name: 'Ngày mai' }).getAttribute('aria-pressed')).toBe(
      'true',
    );
    fireEvent.click(screen.getByRole('button', { name: 'Hoàn thành' }));
    await waitFor(() => expect(onComplete).toHaveBeenCalled());
    const next = onComplete.mock.calls[0]?.[1].nextAt;
    // 09:00 ngày 24/12/2026 giờ Việt Nam = 02:00 UTC.
    expect(next?.toISOString()).toBe('2026-12-24T02:00:00.000Z');
  });
});
