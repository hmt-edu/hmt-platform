// Hàm thuần của CH-08 Chiến dịch marketing: kiểu dữ liệu, nhãn, bộ lọc, chuyển ngày. Có kiểm thử.
export type CampaignRow = {
  id: string;
  name: string;
  starts_on: string | null;
  ends_on: string | null;
  is_active: boolean;
  lead_count: number;
  created_by_name: string | null;
  can_toggle: boolean;
};
export type CampaignPage = { total: number; rows: CampaignRow[] };
export type CampaignFilters = { q?: string; status?: 'DANG_DUNG' | 'NGUNG' };

export const STATUS_OPTIONS = [
  { value: '', label: 'Tất cả' },
  { value: 'DANG_DUNG', label: 'Đang dùng' },
  { value: 'NGUNG', label: 'Ngừng' },
];

/** Bộ lọc gửi máy chủ: bỏ ô trống. */
export function campaignFilters(q: string, status: string): CampaignFilters {
  const filters: CampaignFilters = {};
  const text = q.trim();
  if (text !== '') filters.q = text;
  if (status === 'DANG_DUNG' || status === 'NGUNG') filters.status = status;
  return filters;
}

/** «01/12/2026 – 31/12/2026», «Từ 01/12/2026», «Đến 31/12/2026» hoặc «Chưa đặt thời gian». */
export function periodText(
  from: string | null,
  to: string | null,
  format: (iso: string) => string,
): string {
  if (from && to) return `${format(from)} – ${format(to)}`;
  if (from) return `Từ ${format(from)}`;
  if (to) return `Đến ${format(to)}`;
  return 'Chưa đặt thời gian';
}

export const toIsoDate = (d: Date): string =>
  `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;

/** Tình trạng hiện trên bảng (Soi UX 2, khung SOI2_TS08): Ngừng do người bấm; còn lại theo ngày chạy so với hôm nay (ngày Việt Nam). */
export type CampaignPhase = 'NGUNG' | 'SAP_CHAY' | 'DANG_CHAY' | 'DA_KET_THUC';

export const PHASE_LABEL: Record<CampaignPhase, string> = {
  NGUNG: 'Ngừng',
  SAP_CHAY: 'Sắp chạy',
  DANG_CHAY: 'Đang chạy',
  DA_KET_THUC: 'Đã kết thúc',
};

/** `today` là ngày Việt Nam dạng YYYY-MM-DD; ngày chạy cũng là YYYY-MM-DD nên so chuỗi là so ngày. */
export function campaignPhase(
  c: Pick<CampaignRow, 'is_active' | 'starts_on' | 'ends_on'>,
  today: string,
): CampaignPhase {
  if (!c.is_active) return 'NGUNG';
  if (c.starts_on !== null && c.starts_on > today) return 'SAP_CHAY';
  if (c.ends_on !== null && c.ends_on < today) return 'DA_KET_THUC';
  return 'DANG_CHAY';
}
