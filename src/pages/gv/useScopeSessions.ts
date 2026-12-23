// Lịch dạy: tải buổi cho các góc nhìn ngoài «Tuần này» (dùng chung kiểu Danh sách và Kanban). Máy chủ lọc (R-GV-08).
import { useQuery } from '@tanstack/react-query';
import { rpc, useDb } from '../../lib/db';
import { NOT_EXPORTED_LABEL, type ListScope } from './scheduleListLogic';
import { addDays, type MySessionsResult } from './todayLogic';
import { LOOKBACK_DAYS } from './todoLogic';

const ROW_LIMIT = 100; // allow-number: trần số dòng một lần gọi của máy chủ
/** Kanban mặc định: hôm nay và sáu ngày sau (R-GV-18 «7 ngày tới»). */
const AHEAD_DAYS = 6; // allow-number: bảy ngày tính cả hôm nay

export type FetchedScope = ListScope | '7_ngay';

function paramsOf(scope: FetchedScope, todayKey: string, weekStart: string | undefined) {
  if (scope === 'no') return { p_mode: 'CAN_LAM', p_limit: ROW_LIMIT };
  if (scope === 'chua_xuat')
    return {
      p_mode: 'NGAY',
      p_from: addDays(todayKey, -LOOKBACK_DAYS),
      p_to: todayKey,
      p_labels: [NOT_EXPORTED_LABEL],
      p_limit: ROW_LIMIT,
    };
  const from = scope === 'tuan' ? (weekStart ?? todayKey) : todayKey;
  return { p_mode: 'NGAY', p_from: from, p_to: addDays(from, AHEAD_DAYS), p_limit: ROW_LIMIT };
}

/**
 * Danh sách: «Tuần này» trang đã tải sẵn nên không gọi. Kanban truyền `kanban`: tự tải cả «Tuần này», kèm buổi Huỷ
 * cho cột «Huỷ» (migration 760). Danh sách trên điện thoại cũng truyền để có chip «Huỷ».
 */
export function useScopeSessions(
  scope: FetchedScope,
  todayKey: string,
  kanban?: { weekStart: string },
  classId: string | null = null,
  /** Tắt hẳn khi trang đã có dữ liệu (máy tính tải một lần cho cả ba kiểu xem). */
  enabled = true,
) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['gv-schedule-list', scope, todayKey, kanban?.weekStart ?? null, classId],
    enabled: enabled && (scope !== 'tuan' || kanban !== undefined),
    queryFn: () =>
      rpc<MySessionsResult>(supabase, 'teacher_my_sessions', {
        ...paramsOf(scope, todayKey, kanban?.weekStart),
        ...(kanban ? { p_include_cancelled: true } : {}),
        // Lịch dạy mở từ một lớp (?lop=): máy chủ lọc theo lớp (p_class_id, migration 741), vẫn chỉ buổi của mình.
        ...(classId ? { p_class_id: classId } : {}),
      }),
  });
}
