// Màn «Thu nợ» của Khối Kinh doanh (Code E dựng theo bản mẫu 24/12). Tệp chờ của khung menu: Code E thay cả tệp này.
import { KD_SCREENS } from '../reportNav';
import { ScreenPending } from '../ReportPages';

const LABEL = KD_SCREENS.find((s) => s.key === 'thu-no')?.label ?? '';

export function ThuNoPage() {
  return <ScreenPending title={LABEL} />;
}
