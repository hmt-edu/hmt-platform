// Soi UX TS dòng 47 (khung VC01): nút «Hoàn thành» ngay dòng lịch hẹn ở Việc của tôi mở thẳng hộp Hoàn thành.
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { render, waitFor } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import type { AppointmentRow } from '../lich-hen/appointmentTypes';

const ROW: AppointmentRow = {
  id: 'a1',
  activity_code: 'CALL',
  scheduled_at: '2026-12-24T02:00:00Z',
  title: 'Gọi tư vấn giả',
  status: 'CHUA_LAM',
  owner_id: 'u1',
  owner_name: null,
  lead_id: null,
  lead_code: null,
  opportunity_id: null,
  opportunity_code: null,
  student_test_id: null,
  student_test_code: null,
  is_auto_reminder: false,
  record_code: null,
  record_label: null,
  cancel_reason_code: null,
  branch_code: 'CS9',
};

vi.mock('../../lib/db', () => ({
  useDb: () => ({}),
  useIntSetting: () => 100,
  rpc: () => Promise.resolve({ total: 1, rows: [ROW] }),
  errorOf: (e: unknown) => ({ message: String(e) }),
}));

import { WorkAppointmentDialog } from './WorkAppointmentDialog';

function setup(autoComplete: boolean, canEdit = true) {
  const onComplete = vi.fn();
  const onClose = vi.fn();
  const actionsApi = {
    actions: {
      canEdit,
      canCancel: false,
      busyId: null,
      onComplete,
      onReschedule: vi.fn(),
      onCancel: vi.fn(),
      onReopen: vi.fn(),
    },
    activityName: () => 'Gọi điện',
  } as never;
  render(
    <QueryClientProvider client={new QueryClient()}>
      <WorkAppointmentDialog
        id="a1"
        dueAt={ROW.scheduled_at}
        actionsApi={actionsApi}
        onClose={onClose}
        autoComplete={autoComplete}
      />
    </QueryClientProvider>,
  );
  return { onComplete, onClose };
}

describe('hộp lịch hẹn ở Việc của tôi', () => {
  it('mở từ nút Hoàn thành ngay dòng: đóng khung chi tiết, mở hộp Hoàn thành đúng một lần', async () => {
    const { onComplete, onClose } = setup(true);
    await waitFor(() => expect(onComplete).toHaveBeenCalledTimes(1));
    expect(onComplete).toHaveBeenCalledWith(ROW);
    expect(onClose).toHaveBeenCalled();
  });

  it('mở bằng «Mở lịch hẹn»: chỉ hiện chi tiết, không tự mở hộp Hoàn thành', async () => {
    const { onComplete } = setup(false);
    await new Promise((r) => setTimeout(r, 50));
    expect(onComplete).not.toHaveBeenCalled();
  });

  it('không có quyền sửa lịch hẹn: không tự mở hộp Hoàn thành', async () => {
    const { onComplete } = setup(true, false);
    await new Promise((r) => setTimeout(r, 50));
    expect(onComplete).not.toHaveBeenCalled();
  });
});
