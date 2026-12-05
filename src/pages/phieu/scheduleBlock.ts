// Nội dung phiếu Đổi lịch cho người duyệt xem trên màn phiếu (A-1205-03): hành động, buổi hoặc lớp nào, ngày giờ mới. Dựng từ dữ liệu phiếu đã chụp lúc tạo.
import { SCHEDULE_ACTIONS, sessionLabel, type ScheduleSession } from './scheduleTaskForm';

type SchedulePayload = {
  action?: string | undefined;
  session_id?: string | undefined;
  class_id?: string | undefined;
  date?: string | undefined;
  start?: string | undefined;
  end?: string | undefined;
};

export type ScheduleRow = { label: string; value: string };

const hhmm = (t: string) => t.slice(0, 5);

/** Các dòng «nhãn: giá trị» của khối nội dung; dòng không biết thì bỏ, không ghi trống. */
export function scheduleRows(
  payload: SchedulePayload,
  sessions: ScheduleSession[],
  classes: ReadonlyMap<string, string>,
  formatDate: (iso: string) => string,
): ScheduleRow[] {
  const rows: ScheduleRow[] = [];
  const action = SCHEDULE_ACTIONS.find((a) => a.value === payload.action);
  if (action) rows.push({ label: 'Hành động', value: action.label });
  const when =
    payload.date && payload.start && payload.end
      ? `${formatDate(payload.date)} ${hhmm(payload.start)}–${hhmm(payload.end)}`
      : '';
  if (payload.action === 'DOI_BUOI') {
    const session = sessions.find((s) => s.id === payload.session_id);
    if (session) rows.push({ label: 'Buổi cần dời', value: sessionLabel(session, formatDate) });
    if (when) rows.push({ label: 'Ngày giờ mới', value: when });
  } else if (payload.action === 'HOC_BU') {
    const className = payload.class_id ? classes.get(payload.class_id) : undefined;
    if (className) rows.push({ label: 'Lớp học bù', value: className });
    if (when) rows.push({ label: 'Ngày giờ học bù', value: when });
  }
  return rows;
}
