// Số thông báo chưa đọc của tôi (RLS notification_read_own): chuông và khối «Thông báo» Trang chủ cổng Giáo viên dùng chung.
import { useQuery } from '@tanstack/react-query';
import { useDb } from '../lib/db';

const REFRESH_MS = 60_000; // allow-number: chu kỳ làm mới số chưa đọc (một phút), không phải số nghiệp vụ

export function useUnreadNotifications() {
  const supabase = useDb();
  return useQuery({
    queryKey: ['notification-unread'],
    refetchInterval: REFRESH_MS,
    queryFn: async () => {
      const { count, error } = await supabase
        .schema('app')
        .from('notification')
        .select('id', { count: 'exact', head: true })
        .is('read_at', null);
      if (error) throw error;
      return count ?? 0;
    },
  });
}
