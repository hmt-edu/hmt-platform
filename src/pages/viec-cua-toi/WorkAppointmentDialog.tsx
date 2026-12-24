// Hộp một lịch hẹn mở từ thẻ việc (Trang chủ, «Việc của tôi»): ?lich=<id>&gio=<giờ hẹn>. Thẻ việc chỉ có mã lịch và giờ hẹn,
// nên tra bằng app.list_appointments trong cửa sổ một giây quanh giờ hẹn rồi lấy đúng mã.
import { useQuery } from '@tanstack/react-query';
import { useEffect, useRef } from 'react';
import type { useAppointmentActions } from '../../features/appointments/useAppointmentActions';
import { errorOf, rpc, useDb, useIntSetting } from '../../lib/db';
import { Button } from '../../ui/Button';
import { Skeleton } from '../../ui/Data';
import { Alert } from '../../ui/Feedback';
import { Dialog } from '../../ui/Overlays';
import { CalendarDetail } from '../lich-hen/AppointmentParts';
import type { AppointmentPage } from '../lich-hen/appointmentTypes';
import { closingActions } from '../lich-hen/closingActions';
import { appointmentWindow } from './workLogic';

export function WorkAppointmentDialog({
  id,
  dueAt,
  actionsApi,
  onClose,
  autoComplete = false,
}: {
  id: string;
  dueAt: string;
  /** Nút «Hoàn thành» ngay dòng việc (Soi UX TS dòng 47): tìm thấy lịch chưa làm thì mở thẳng hộp Hoàn thành. */
  autoComplete?: boolean;
  actionsApi: ReturnType<typeof useAppointmentActions>;
  onClose: () => void;
}) {
  const supabase = useDb();
  const maxPage = useIntSetting('list_page_size_max');
  const range = appointmentWindow(dueAt);
  const query = useQuery({
    queryKey: ['appointment-list', 'work-one', id, dueAt, maxPage],
    enabled: range !== null && maxPage !== null,
    queryFn: () =>
      rpc<AppointmentPage>(supabase, 'list_appointments', {
        p_filters: range,
        p_sort: 'time_asc',
        p_limit: maxPage,
        p_offset: 0,
      }),
  });
  const row = query.data?.rows.find((r) => r.id === id);
  const missing = range === null || (query.data !== undefined && !row);
  const started = useRef(false);
  const actions = closingActions(actionsApi.actions, onClose);
  useEffect(() => {
    if (!autoComplete || started.current || !row) return;
    if (row.status !== 'CHUA_LAM' || !actionsApi.actions.canEdit) return;
    started.current = true;
    actions.onComplete(row);
  }, [autoComplete, row, actions, actionsApi.actions.canEdit]);
  return (
    <Dialog
      open
      onOpenChange={(open) => !open && onClose()}
      title="Lịch hẹn"
      footer={<Button onClick={onClose}>Đóng</Button>}
    >
      {query.isError ? (
        <Alert tone="danger">{errorOf(query.error).message}</Alert>
      ) : row ? (
        <CalendarDetail
          row={row}
          activity={actionsApi.activityName(row.activity_code)}
          actions={actions}
        />
      ) : missing ? (
        <p className="text-fg-muted">Không tìm thấy lịch hẹn này. Lịch có thể đã được dời.</p>
      ) : (
        <Skeleton className="h-24" />
      )}
    </Dialog>
  );
}
