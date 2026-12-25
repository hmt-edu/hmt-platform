// Danh sách Thông báo của chính mình (Q-197, khung danh_sach, danh_sach_trong; Chat 13:41 25/12): dữ liệu và hàm thuần.
// Máy chủ: app.list_my_notifications(...) (mig 1106 của code-b): phân trang, lọc Chưa đọc, loại, khoảng ngày (giờ VN) ở máy chủ;
// trả cả tên loại và tên người gửi (Sale không đọc được bảng tài khoản). Không tải cả bảng.
import { keepPreviousData, useQuery } from '@tanstack/react-query';
import { rpc, useDb } from '../../lib/db';
import { toIsoDate } from '../../lib/dateText';

export type MyNotification = {
  id: string;
  kind: string;
  kind_name: string;
  title: string;
  entity_type: string | null;
  entity_id: string | null;
  ref_kind: string | null;
  /** null: do hệ thống tạo. */
  actor_name: string | null;
  read_at: string | null;
  created_at: string;
};

export type ReadFilter = 'all' | 'unread';

export type NotificationFilters = {
  read: ReadFilter;
  /** Mã loại; rỗng là tất cả loại. */
  kind: string;
  from: Date | null;
  to: Date | null;
};

export const EMPTY_FILTERS: NotificationFilters = { read: 'all', kind: '', from: null, to: null };

/** Tham số gửi máy chủ: trang tính từ 1. */
export function listParams(f: NotificationFilters, page: number, size: number) {
  return {
    p_unread_only: f.read === 'unread',
    p_kinds: f.kind ? [f.kind] : null,
    p_from: f.from ? toIsoDate(f.from) : null,
    p_to: f.to ? toIsoDate(f.to) : null,
    p_offset: (page - 1) * size,
    p_limit: size,
  };
}

/** Lọc gì ngoài mặc định chưa: khung trống nói «không có thông báo khớp» thay vì «chưa có thông báo nào». */
export function isFiltered(f: NotificationFilters): boolean {
  return f.read !== 'all' || f.kind !== '' || f.from !== null || f.to !== null;
}

/** Từ ngày sau Đến ngày: câu báo lỗi, chưa gọi máy chủ. */
export function rangeError(f: NotificationFilters): string | null {
  return f.from && f.to && f.from > f.to ? 'Từ ngày phải trước hoặc bằng Đến ngày.' : null;
}

export const SYSTEM_SENDER = 'Hệ thống';

export function useMyNotifications(f: NotificationFilters, page: number, size: number | null) {
  const supabase = useDb();
  const params = size === null ? null : listParams(f, page, size);
  return useQuery({
    queryKey: ['my-notifications', params],
    enabled: params !== null && rangeError(f) === null,
    placeholderData: keepPreviousData,
    queryFn: () =>
      rpc<{ total: number; rows: MyNotification[] }>(
        supabase,
        'list_my_notifications',
        params ?? {},
      ),
  });
}
