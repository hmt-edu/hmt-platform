// @vitest-environment jsdom
import { cleanup, render, screen } from '@testing-library/react';
import { afterEach, describe, expect, it } from 'vitest';
import { UpcomingActivities } from './UpcomingActivities';

afterEach(cleanup);

// Soi UX TS dòng 36 (HMT-11): ngày giờ lịch nhắc có thứ, như «Ngày giờ test».
describe('Hoạt động sắp tới', () => {
  it('ngày giờ lịch hẹn ghi kèm thứ', () => {
    render(
      <UpcomingActivities
        rows={[
          {
            id: 'a',
            activity_code: 'CALL',
            scheduled_at: '2030-12-25T02:00:00Z',
            title: 'Nhắc test Toán',
            status: 'CHUA_LAM',
            owner_id: 'u',
            owner_name: null,
            is_auto_reminder: false,
          },
        ]}
        activityName={() => 'Gọi điện'}
        canEdit={false}
        canCancel={false}
        busyId={null}
        onComplete={() => undefined}
        onReschedule={() => undefined}
        onCancel={() => undefined}
      />,
    );
    expect(screen.getByText(/^T4 25\/12\/2030 09:00/)).toBeTruthy();
  });
});
