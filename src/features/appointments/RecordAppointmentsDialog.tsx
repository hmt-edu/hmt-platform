// Mọi lịch hẹn của một bản ghi (Lead, Cơ hội, Phiếu Test), mở bằng nút số «Lịch hẹn» trên bản ghi. Khối «Hoạt động sắp tới»
// chỉ có lịch Chưa làm; hộp này giữ chỗ xem lịch đã xong, đã huỷ và «Mở lại» sau khi bỏ màn danh sách Lịch hẹn.
// Danh sách phân trang ở máy chủ (app.list_appointments); quyền và phạm vi do máy chủ quyết.
import { useState } from 'react';
import { formatDateTimeWeekday } from '../../lib/format';
import { useAccess } from '../../nav/AccessContext';
import { Button } from '../../ui/Button';
import { Tag, type Column } from '../../ui/Data';
import { Dialog } from '../../ui/Overlays';
import { PagedTable } from '../../pages/khach-hang/PagedTable';
import { AppointmentButtons } from '../../pages/lich-hen/AppointmentParts';
import { STATUS_TONE } from '../../pages/lich-hen/appointmentTone';
import { STATUS_LABEL, type AppointmentRow } from '../../pages/lich-hen/appointmentTypes';
import { closingActions } from '../../pages/lich-hen/closingActions';
import { useLeadCatalogs } from '../../pages/lead/useCatalogs';
import { useAppointmentActions } from './useAppointmentActions';

export type RecordAppointmentFilter =
  { lead_id: string } | { opportunity_id: string } | { student_test_id: string };

export function useRecordAppointmentList(
  filter: RecordAppointmentFilter | null,
  code: string,
): { openList: () => void; dialogs: React.ReactNode } {
  const [open, setOpen] = useState(false);
  const catalogs = useLeadCatalogs();
  const allowed = useAccess().can('APPOINTMENT', 'XEM');
  const { actions, activityName, dialogs } = useAppointmentActions(catalogs);
  // Đóng danh sách trước khi mở hộp thao tác, để không chồng hai hộp thoại.
  const rowActions = closingActions(actions, () => setOpen(false));
  const columns: Column<AppointmentRow>[] = [
    {
      key: 'time',
      header: 'Thời gian',
      primary: true,
      cell: (r) => formatDateTimeWeekday(r.scheduled_at),
    },
    {
      key: 'activity',
      header: 'Nội dung',
      cell: (r) => {
        const name = activityName(r.activity_code);
        return r.title === name ? name : `${name} · ${r.title}`;
      },
    },
    { key: 'owner', header: 'Phụ trách', cell: (r) => r.owner_name ?? '—' },
    {
      key: 'status',
      header: 'Tình trạng',
      cell: (r) => <Tag tone={STATUS_TONE[r.status]}>{STATUS_LABEL[r.status]}</Tag>,
    },
    {
      key: 'actions',
      header: 'Thao tác',
      cell: (r) => <AppointmentButtons row={r} actions={rowActions} oneLine />,
    },
  ];
  return {
    openList: () => setOpen(true),
    dialogs: (
      <>
        <Dialog
          open={open && filter !== null}
          onOpenChange={setOpen}
          wide
          title={`Lịch hẹn của ${code}`}
          footer={<Button onClick={() => setOpen(false)}>Đóng</Button>}
        >
          {filter && (
            <PagedTable<AppointmentRow>
              caption="Lịch hẹn"
              fn="list_appointments"
              queryRoot="appointment-list"
              filters={filter}
              sort="time_desc"
              columns={columns}
              rowKey={(r) => r.id}
              allowed={allowed}
              empty="Chưa có lịch hẹn."
              denied="Bạn không có quyền xem lịch hẹn."
            />
          )}
        </Dialog>
        {dialogs}
      </>
    ),
  };
}
