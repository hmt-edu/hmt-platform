// Thanh giai đoạn của màn tạo yêu cầu buổi (khung BUOI07..09_tao): mờ vì yêu cầu chưa lưu.
import { StageBar } from '../../ui/Stage';

const STEPS = [
  { code: 'NHAP', label: 'Nháp' },
  { code: 'CHO_DUYET', label: 'Chờ duyệt' },
  { code: 'DA_DUYET', label: 'Đã duyệt' },
];

export function RequestStage() {
  return <StageBar steps={STEPS} current="NHAP" disabled showCode={false} />;
}
