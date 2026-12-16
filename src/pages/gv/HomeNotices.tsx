// Trang chủ S01, khối «Thông báo»: ba thông báo mới nhất của tôi (RLS notification_read_own, như chuông). Lỗi thì ẩn dòng.
import { keepPreviousData, useQuery } from '@tanstack/react-query';
import { Link } from 'react-router';
import { fetchRows, useDb } from '../../lib/db';
import { useUnreadNotifications } from '../../layout/useUnreadNotifications';
import { noticeTime, notificationPath, type NotificationRow } from '../../layout/notificationLogic';
import { cn } from '../../ui/cn';
import { HOME_CARD, HomeCardHead } from './HomeCard';

const SHOWN = 3; // allow-number: số thông báo hiện ở Trang chủ theo khung S01 (hiển thị)

/** Chấm cam: yêu cầu cần giáo viên bổ sung thông tin; còn lại chấm xanh, kể cả nhắc hoàn tất buổi (artifact S01, Ra soát 15/12). */
const noticeNeedsAction = (kind: string) => kind.includes('BO_SUNG');

export function HomeNotices() {
  const supabase = useDb();
  const unread = useUnreadNotifications();
  // «Xem tất cả» ở đầu khối (artifact S01) mở trang Thông báo; khối chỉ hiện ba thông báo mới nhất.
  const limit = SHOWN;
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
      <HomeCardHead
        id="gv-notices"
        icon="bell"
        title="Thông báo"
        count={unread.data}
        link={{ to: '/gv/thong-bao', text: 'Xem tất cả' }}
      />
      {rows.length === 0 ? (
        <p className="flex flex-1 items-center justify-center text-center text-body text-fg-muted">
          {query.isPending ? 'Đang tải…' : 'Chưa có thông báo.'}
        </p>
      ) : (
        // Khối cao theo cột (Trang chủ một màn, Chat 23:18): danh sách cuộn riêng, xếp từ trên xuống.
        <ul className="flex min-h-0 flex-1 flex-col gap-2 overflow-y-auto">
          {rows.map((n) => {
            const to = notificationPath(n);
            return (
              <li key={n.id} className="flex items-start gap-2">
                <span
                  aria-hidden="true"
                  className={cn(
                    'mt-2 size-2 shrink-0 rounded-full',
                    noticeNeedsAction(n.kind) ? 'bg-brand-600' : 'bg-info-solid',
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
    </section>
  );
}
