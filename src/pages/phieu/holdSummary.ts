// Soi UX CSKH dòng 30 (mig 1067): nội dung phiếu Bảo lưu cho người duyệt: khoảng ngày và giờ còn giữ, không chỉ «Số tháng».
import { formatDate, formatNumber } from '../../lib/format';

/** Kết quả app.hold_task_summary (mig 1067). */
export type HoldTaskSummary = {
  source: 'BAN_GHI' | 'PHIEU' | 'SO_THANG';
  start_date: string | null;
  return_date: string | null;
  hold_status: string | null;
  months: number | null;
  remaining_hours: number | null;
};

type Payload = { start_date?: string; return_date?: string; months?: number };

/** Các dòng hiện ở mục «Nội dung bảo lưu». Chưa tải xong tóm tắt thì dựng từ phiếu (như trước). */
export function holdSummaryFields(
  summary: HoldTaskSummary | undefined,
  payload: Payload,
): { label: string; value: string }[] {
  const source = summary?.source ?? (payload.return_date !== undefined ? 'PHIEU' : 'SO_THANG');
  const start = summary ? summary.start_date : (payload.start_date ?? null);
  const end = summary ? summary.return_date : (payload.return_date ?? null);
  const months = summary ? summary.months : (payload.months ?? null);
  const rows: { label: string; value: string }[] = [];
  if (source === 'SO_THANG') {
    // Phiếu cũ (trước 968): bảo lưu bắt đầu ở ngày thực hiện phiếu, nên chưa có ngày cụ thể.
    rows.push({ label: 'Số tháng bảo lưu', value: months !== null ? `${months} tháng` : '' });
    rows.push({ label: 'Ngày bắt đầu', value: 'Ngày thực hiện phiếu' });
  } else {
    // Gia hạn không có ngày bắt đầu: nối tiếp bản đang chạy.
    rows.push({
      label: 'Ngày bắt đầu',
      value: start ? formatDate(start) : 'Nối tiếp bảo lưu đang chạy',
    });
    rows.push({ label: 'Ngày học lại', value: end ? formatDate(end) : '' });
  }
  if (summary && summary.remaining_hours !== null)
    rows.push({ label: 'Giờ còn giữ', value: `${formatNumber(summary.remaining_hours)} giờ` });
  return rows;
}
