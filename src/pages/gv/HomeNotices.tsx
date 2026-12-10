// Trang chủ S01, khối «Thông báo»: ba thông báo mới nhất của tôi (RLS notification_read_own, như chuông). Lỗi thì ẩn dòng.
import { keepPreviousData, useQuery } from '@tanstack/react-query';
import { useState } from 'react';
import { Link } from 'react-router';
import { fetchRows, useDb, useIntSetting } from '../../lib/db';
import { useUnreadNotifications } from '../../layout/useUnreadNotifications';
import { noticeTime, notificationPath, type NotificationRow } from '../../layout/notificationLogic';
import { cn } from '../../ui/cn';
import { HOME_CARD, HomeCardHead } from './HomeCard';

const SHOWN = 3; // allow-number: số thông báo hiện ở Trang chủ theo khung S01 (hiển thị)

export function HomeNotices() {
  const supabase = useDb();
  const unread = useUnreadNotifications();
  // Cổng Giáo viên chưa có trang thông báo riêng: «Xem tất cả» mở rộng ngay trong khối.
  const [all, setAll] = useState(false);
  const pageSize = useIntSetting('list_page_size_default');
  const limit = all && pageSize !== null ? pageSize : SHOWN;
  const query = useQuery({
    queryKey: ['notification-list', 'home', limit],
    placeholderData: keepPreviousData,
    retry: false,
    queryFn: async () =>
      (
        await fetchRows<NotificationRow>(
          supabase
            .schema('app')
            .from('notification')
            .select('id, kind, title, entity_type, entity_id, actor_id, read_at, created_at')
            .order('created_at', { ascending: false })
            .limit(limit),
        )
      ).rows,
  });
  const rows = query.data ?? [];
  return (
    <section aria-labelledby="gv-notices" className={HOME_CARD}>
      <HomeCardHead id="gv-notices" icon="bell" title="Thông báo" count={unread.data} />
      {rows.length === 0 ? (
        <p className="text-body text-fg-muted">
          {query.isPending ? 'Đang tải…' : 'Chưa có thông báo.'}
        </p>
      ) : (
        <ul className="flex flex-col gap-1">
          {rows.map((n) => {
            const to = notificationPath(n);
            return (
              <li key={n.id} className="flex items-start gap-2">
                <span
                  aria-hidden="true"
                  className={cn(
                    'mt-1.5 size-2 shrink-0 rounded-full',
                    n.read_at ? 'bg-border-strong' : 'bg-brand-600',
                  )}
                />
                {/* Đường dẫn CRM không mở được ở cổng Giáo viên nên chỉ nối khi đích thuộc /gv. */}
                {to?.startsWith('/gv') ? (
                  <Link to={to} className="focus-ring tap min-w-0 flex-1 hover:underline">
                    {n.title}
                  </Link>
                ) : (
                  <span className="min-w-0 flex-1">{n.title}</span>
                )}
                <span className="shrink-0 text-caption text-fg-muted tabular">
                  {noticeTime(n.created_at, new Date())}
                </span>
              </li>
            );
          })}
        </ul>
      )}
      {rows.length >= SHOWN && (
        <button
          type="button"
          className="focus-ring tap self-start font-semibold text-link hover:underline"
          onClick={() => setAll(!all)}
        >
          {all ? 'Thu gọn' : 'Xem tất cả'}
        </button>
      )}
    </section>
  );
}
