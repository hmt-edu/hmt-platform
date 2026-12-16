import { Link } from 'react-router';
import { useSessionOverview } from '../pages/gv/useSessionContent';
import { Icon } from '../ui/icons';

/** Tên bước theo đoạn cuối đường dẫn /gv/buoi/:id/<bước>; không có đoạn cuối là màn Buổi dạy (S03). */
const STEP_LABEL: Record<string, string> = {
  'diem-danh': 'Điểm danh',
  'noi-dung': 'Nội dung buổi',
  'cham-nhan-xet': 'Nhận xét & BTVN',
  'cham-kiem-tra': 'Chấm điểm',
  'cham-btvn': 'Chấm BTVN cũ',
  'gui-phu-huynh': 'Gửi phụ huynh',
};

/**
 * Thanh trên các màn buổi dạy theo artifact S03 (Chat 21:29 mục 6, 22:18): «Buổi dạy › Lớp – Cơ sở › Bước», thay cho
 * «‹ Quay lại │ tên bước». «Buổi dạy» về màn Buổi dạy của chính buổi này; tên lớp và cơ sở lấy từ tổng quan buổi
 * (cùng bộ nhớ đệm với các màn trong buổi); «Lớp – Cơ sở» là liên kết về màn Lớp (e2e GV-11 G3).
 */
export function GvSessionTrail({ sessionId, step }: { sessionId: string; step: string | null }) {
  const overview = useSessionOverview(sessionId).data;
  const place = [overview?.class_name ?? overview?.class_code, overview?.branch_name]
    .filter(Boolean)
    .join(' – ');
  const last = step ? (STEP_LABEL[step] ?? 'Buổi dạy') : 'Buổi dạy';
  return (
    <nav aria-label="Đường dẫn" className="min-w-0 flex-1">
      <ol className="flex min-w-0 items-center gap-2 text-body">
        <li className="shrink-0">
          <Link
            to={`/gv/buoi/${sessionId}`}
            className="focus-ring rounded-control font-normal text-brand-700 hover:underline"
          >
            Buổi dạy
          </Link>
        </li>
        {place && (
          <li className="flex min-w-0 items-center gap-2">
            <Icon name="chevronRight" size={16} />
            {overview?.class_id ? (
              <Link
                to={`/gv/lop/${overview.class_id}`}
                className="focus-ring truncate rounded-control text-fg-muted hover:underline"
              >
                {place}
              </Link>
            ) : (
              <span className="truncate text-fg-muted">{place}</span>
            )}
          </li>
        )}
        <li aria-current="page" className="flex min-w-0 items-center gap-2">
          <Icon name="chevronRight" size={16} />
          <span className="truncate font-bold text-fg">{last}</span>
        </li>
      </ol>
    </nav>
  );
}
