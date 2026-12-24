// Màn «Tái tục, xem trước T+2» của Khối Kinh doanh (Code B dựng theo bản mẫu 24/12). Tệp chờ của khung menu: Code B thay cả tệp này.
import { KD_SCREENS } from '../reportNav';
import { ScreenPending } from '../ReportPages';

const LABEL = KD_SCREENS.find((s) => s.key === 'tai-tuc')?.label ?? '';

export function TaiTucPage() {
  return <ScreenPending title={LABEL} />;
}
