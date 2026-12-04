// Dòng nguồn tạo và «Cập nhật lần cuối … bởi …» ở hồ sơ phụ huynh, học sinh (D-30-10). Máy chủ: app.get_record_origin (migration 746).
import { useQuery } from '@tanstack/react-query';
import { rpc, useDb } from '../../lib/db';
import { formatDate, formatDateTime } from '../../lib/format';

export type RecordOrigin = {
  origin_type: 'NHAP_DU_LIEU' | 'CO_HOI' | 'PHIEU_TEST' | 'HOC_THU' | 'DON_HANG' | null;
  origin_code: string | null;
  created_at: string;
  updated_at: string;
  updated_by_name: string | null;
};

const AUTO_FROM = {
  CO_HOI: 'cơ hội',
  PHIEU_TEST: 'phiếu test',
  HOC_THU: 'buổi học thử của cơ hội',
  DON_HANG: 'đơn hàng',
} as const;

/** Máy chủ không xác định được nguồn thì «—», không đoán. */
export function originText(o: RecordOrigin): string {
  if (o.origin_type === null) return '—';
  const on = `ngày ${formatDate(o.created_at)}`;
  if (o.origin_type === 'NHAP_DU_LIEU') return `Nhập từ dữ liệu cũ ${on}`;
  return `Tạo tự động từ ${AUTO_FROM[o.origin_type]} ${o.origin_code ?? ''} ${on}`;
}

export function updatedText(o: Pick<RecordOrigin, 'updated_at' | 'updated_by_name'>): string {
  const at = formatDateTime(o.updated_at);
  return o.updated_by_name ? `${at} bởi ${o.updated_by_name}` : at;
}

export function useRecordOrigin(kind: 'PARENT' | 'STUDENT', id: string) {
  const supabase = useDb();
  const query = useQuery({
    // Bắt đầu bằng 'parent-record' để lưu hồ sơ xong (useRefreshCustomers) là đọc lại.
    queryKey: ['parent-record', 'origin', kind, id],
    retry: false,
    queryFn: () => rpc<RecordOrigin>(supabase, 'get_record_origin', { p_kind: kind, p_id: id }),
  });
  const waiting = query.isError ? 'Không tải được' : 'Đang tải…';
  return {
    origin: query.data ? originText(query.data) : waiting,
    updated: query.data ? updatedText(query.data) : waiting,
  };
}
