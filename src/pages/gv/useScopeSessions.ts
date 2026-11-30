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

/** «Tuần này» trang đã tải sẵn nên không gọi. */
export function useScopeSessions(scope: FetchedScope, todayKey: string) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['gv-schedule-list', scope, todayKey],
    enabled: scope !== 'tuan',
    queryFn: () =>
      rpc<MySessionsResult>(
        supabase,
        'teacher_my_sessions',
        scope === 'no'
          ? { p_mode: 'CAN_LAM', p_limit: ROW_LIMIT }
          : scope === 'chua_xuat'
            ? {
                p_mode: 'NGAY',
                p_from: addDays(todayKey, -LOOKBACK_DAYS),
                p_to: todayKey,
                p_labels: [NOT_EXPORTED_LABEL],
                p_limit: ROW_LIMIT,
              }
            : {
                p_mode: 'NGAY',
                p_from: todayKey,
                p_to: addDays(todayKey, AHEAD_DAYS),
                p_limit: ROW_LIMIT,
              },
      ),
  });
}
