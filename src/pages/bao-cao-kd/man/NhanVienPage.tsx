// Màn «So sánh nhân viên» của Khối Kinh doanh (Code D dựng theo bản mẫu 24/12). Tệp chờ của khung menu: Code D thay cả tệp này.
import { KD_SCREENS } from '../reportNav';
import { ScreenPending } from '../ReportPages';

const LABEL = KD_SCREENS.find((s) => s.key === 'nhan-vien')?.label ?? '';

export function NhanVienPage() {
  return <ScreenPending title={LABEL} />;
}
