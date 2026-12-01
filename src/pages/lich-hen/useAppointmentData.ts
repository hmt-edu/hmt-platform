// Lịch hẹn trong một cửa sổ ngày (Lịch tuần của «Việc của tôi»). Lọc ở cơ sở dữ liệu.
import { keepPreviousData, useQuery } from '@tanstack/react-query';
import { rpc, useDb } from '../../lib/db';
import type { AppointmentPage } from './appointmentTypes';

/** Bộ lọc gửi app.list_appointments. */
export type AppointmentFilters = Record<string, unknown>;

/** Lịch hẹn trong cửa sổ đang xem của kiểu Lịch: tải từng trang tới khi đủ (tối đa `maxPages` trang) rồi dừng. */
export function useCalendarAppointments(
  filters: AppointmentFilters,
  pageSize: number | null,
  maxPages: number,
  enabled: boolean,
) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['appointment-calendar', filters, pageSize],
    enabled: enabled && pageSize !== null,
    placeholderData: keepPreviousData,
    queryFn: async () => {
      const rows: AppointmentPage['rows'] = [];
      let total = 0;
      for (let page = 0; page < maxPages; page += 1) {
        const result = await rpc<AppointmentPage>(supabase, 'list_appointments', {
          p_filters: filters,
          p_sort: 'time_asc',
          p_limit: pageSize,
          p_offset: page * (pageSize ?? 0),
        });
        total = result.total;
        rows.push(...result.rows);
        if (rows.length >= total || result.rows.length === 0) break;
      }
      return { total, rows, truncated: rows.length < total };
    },
  });
}
