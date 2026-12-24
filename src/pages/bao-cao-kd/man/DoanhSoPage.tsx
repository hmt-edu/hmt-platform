// Màn «Doanh số, HS mới» của Khối Kinh doanh (Code D dựng theo bản mẫu 24/12). Tệp chờ của khung menu: Code D thay cả tệp này.
import { KD_SCREENS } from '../reportNav';
import { ScreenPending } from '../ReportPages';

const LABEL = KD_SCREENS.find((s) => s.key === 'doanh-so')?.label ?? '';

export function DoanhSoPage() {
  return <ScreenPending title={LABEL} />;
}
