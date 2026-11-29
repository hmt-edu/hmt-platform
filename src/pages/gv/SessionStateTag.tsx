import { Tag } from '../../ui/Data';
import type { SessionState } from './todayLogic';

/** Nhãn trạng thái buổi dùng chung cho Hôm nay, Lịch sử buổi của lớp, Lịch dạy. Luôn kèm chữ; sắp diễn ra và đã huỷ màu xám. */
export function SessionStateTag({
  state,
  doneText = 'Hoàn thành',
}: {
  state: SessionState;
  doneText?: string;
}) {
  if (state === 'DA_XONG') return <Tag tone="success">{doneText}</Tag>;
  if (state === 'CAN_HOAN_TAT') return <Tag tone="warning">Cần hoàn tất</Tag>;
  return <Tag>{state === 'DA_HUY' ? 'Đã huỷ' : 'Sắp diễn ra'}</Tag>;
}
