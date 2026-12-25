// Chuông thông báo (CHUNG-12, canvas Đ11): số chưa đọc, danh sách mới nhất, lọc Tất cả / Chưa đọc, bấm để đọc và mở bản ghi,
// "Đánh dấu tất cả đã đọc". Mỗi người chỉ thấy thông báo của mình (RLS notification_read_own). Số chưa đọc tự làm mới mỗi phút.
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { useState } from 'react';
import { Link, useNavigate } from 'react-router';
import { errorOf, fetchRows, rpc, useDb, useIntSetting } from '../lib/db';
import { Icon } from '../ui/icons';
import { cn } from '../ui/cn';
import { Popover } from '../ui/Overlays';
import { useUnreadNotifications } from './useUnreadNotifications';
import { useNotificationCenter } from './notificationCenterContext';
import { MutedStrip, SoundSettingsButton } from './NotificationSoundSettings';
import { useToast } from '../ui/toastContext';
import {
  crmNoticeIcon,
  noticeLook,
  noticeTime,
  notificationPath,
  teacherNotificationPath,
  timeAgo,
  type NotificationRow,
} from './notificationLogic';

export function NotificationBell({
  within,
  allPath,
}: {
  /** Chỉ mở đích thuộc cổng này (ví dụ «/gv»); đích khác thì chỉ đánh dấu đã đọc. */
  within?: string | undefined;
  /** Trang danh sách đầy đủ của cổng; có thì cuối bảng thả hiện «Xem tất cả thông báo» (canvas GV19). */
  allPath?: string | undefined;
} = {}) {
  const supabase = useDb();
  const client = useQueryClient();
  const navigate = useNavigate();
  const toast = useToast();
  const limit = useIntSetting('list_page_size_default');
  const [open, setOpen] = useState(false);
  const [unreadOnly, setUnreadOnly] = useState(false);

  const unread = useUnreadNotifications();
  // Cổng CRM có trung tâm chuông (Q-197): bánh răng chỉnh tiếng, dải tắt tiếng, biểu tượng theo loại. Cổng Giáo viên giữ như cũ.
  const centerCtx = useNotificationCenter();
  const center = within ? null : centerCtx;
  // Ô nổi gộp bấm «Mở»: mở bảng thả, lọc Chưa đọc (so với lần xin trước, đổi trạng thái ngay lúc dựng).
  const unreadRequest = center?.unreadRequest ?? 0;
  const [seenRequest, setSeenRequest] = useState(unreadRequest);
  if (unreadRequest !== seenRequest) {
    setSeenRequest(unreadRequest);
    setUnreadOnly(true);
    setOpen(true);
  }

  const list = useQuery({
    queryKey: ['notification-list', unreadOnly, limit],
    enabled: open && limit !== null,
    queryFn: async () => {
      let q = supabase
        .schema('app')
        .from('notification')
        .select(
          // ref_kind (mig 1106) để mở đúng màn khi entity_type trống (ticket, phiếu nghiệp vụ).
          'id, kind, title, entity_type, entity_id, ref_kind, actor_id, read_at, created_at',
        )
        .order('created_at', { ascending: false })
        .limit(limit ?? 0);
      if (unreadOnly) q = q.is('read_at', null);
      return (await fetchRows<NotificationRow>(q)).rows;
    },
  });

  const refresh = () => {
    void client.invalidateQueries({ queryKey: ['notification-unread'] });
    void client.invalidateQueries({ queryKey: ['notification-list'] });
  };

  async function openOne(n: NotificationRow) {
    try {
      if (!n.read_at) await rpc<number>(supabase, 'mark_notifications_read', { p_id: n.id });
    } finally {
      refresh();
    }
    const path = within ? (teacherNotificationPath(n) ?? notificationPath(n)) : notificationPath(n);
    if (path && (!within || path.startsWith(`${within}/`))) {
      setOpen(false);
      void navigate(path);
    } else if (within) {
      // Ra soát GV19: trước đây bấm xong đứng im; nay báo rõ.
      toast({ tone: 'warning', title: 'Thông báo này không có màn riêng trong cổng Giáo viên' });
    }
  }

  async function readAll() {
    await rpc<number>(supabase, 'mark_notifications_read', { p_all: true });
    refresh();
  }

  const count = unread.data ?? 0;
  const now = new Date();
  const muted = center?.muteUntil != null && center.muteUntil > now;
  return (
    <Popover
      open={open}
      onOpenChange={setOpen}
      align="end"
      className="w-96 p-0"
      trigger={
        // Trigger là chính nút chuông (không bọc thẻ span): Radix gắn aria-haspopup, aria-expanded lên trigger, mà span không hỗ trợ các thuộc tính này (axe aria-allowed-attr).
        <button
          type="button"
          aria-label={count > 0 ? `Thông báo, ${count} chưa đọc` : 'Thông báo'}
          title={count > 0 ? `Thông báo, ${count} chưa đọc` : 'Thông báo'}
          className="focus-ring relative inline-flex size-control shrink-0 items-center justify-center rounded-control text-fg-label hover:bg-hover max-md:size-target"
        >
          {/* Khung tieng_dang_tat: đang tắt tiếng thì chuông gạch chéo, số vẫn tăng. */}
          <Icon name={muted ? 'bellOff' : 'bell'} />
          {count > 0 && (
            <span
              aria-hidden="true"
              className="tabular pointer-events-none absolute -top-0.5 -right-0.5 min-w-4 rounded-full bg-danger px-1 text-center text-caption text-neutral-0"
            >
              {count}
            </span>
          )}
        </button>
      }
    >
      <div className="flex items-center justify-between gap-2 border-b border-border p-3">
        <p className="text-h3 font-semibold">Thông báo</p>
        {center && <SoundSettingsButton center={center} />}
        {!center && (
          <button
            type="button"
            className="focus-ring text-body text-link hover:underline disabled:opacity-50"
            disabled={count === 0}
            onClick={() => void readAll()}
          >
            Đánh dấu tất cả đã đọc
          </button>
        )}
      </div>
      {center && <MutedStrip center={center} now={now} />}
      <div className="flex items-center gap-1 border-b border-border p-2">
        <div className="flex gap-1" role="group" aria-label="Lọc thông báo">
          {[
            { v: false, label: 'Tất cả' },
            { v: true, label: `Chưa đọc (${count})` },
          ].map((o) => (
            <button
              key={String(o.v)}
              type="button"
              aria-pressed={unreadOnly === o.v}
              onClick={() => setUnreadOnly(o.v)}
              className={cn(
                'focus-ring rounded-control px-2.5 py-1 text-body',
                unreadOnly === o.v ? 'bg-surface-subtle font-semibold' : 'text-fg-muted',
              )}
            >
              {o.label}
            </button>
          ))}
        </div>
        {/* Khung bang_tha: «Đánh dấu tất cả đã đọc» cùng hàng với nút lọc. */}
        {center && (
          <button
            type="button"
            className="focus-ring ml-auto px-1 text-body text-link hover:underline disabled:opacity-50"
            disabled={count === 0}
            onClick={() => void readAll()}
          >
            Đánh dấu tất cả đã đọc
          </button>
        )}
      </div>
      <div className="max-h-[60vh] overflow-y-auto">
        {list.isError ? (
          <p className="p-3 text-body text-danger">{errorOf(list.error).message}</p>
        ) : list.isPending ? (
          <p className="p-3 text-body text-fg-muted">Đang tải…</p>
        ) : (list.data ?? []).length === 0 ? (
          <p className="p-3 text-body text-fg-muted">
            {unreadOnly ? 'Không còn thông báo chưa đọc.' : 'Chưa có thông báo.'}
          </p>
        ) : (
          <ul>
            {(list.data ?? []).map((n) => (
              <li key={n.id}>
                <button
                  type="button"
                  onClick={() => void openOne(n)}
                  className={cn(
                    'focus-ring flex w-full gap-2 border-b border-border p-3 text-left hover:bg-surface-subtle',
                    within && !n.read_at && 'bg-brand-50',
                    center && !n.read_at && 'bg-surface-subtle',
                  )}
                >
                  {/* Cổng Giáo viên (artifact GV19): biểu tượng tròn, giờ cụ thể, chấm cam ở bên phải dòng chưa đọc. */}
                  {within && (
                    <span
                      aria-hidden="true"
                      className={cn(
                        'flex size-9 shrink-0 items-center justify-center rounded-full',
                        noticeLook(n.kind).tone,
                      )}
                    >
                      <Icon name={noticeLook(n.kind).icon} size={16} />
                    </span>
                  )}
                  {center && (
                    <Icon
                      name={crmNoticeIcon(n.kind)}
                      size={16}
                      className="mt-0.5 shrink-0 text-fg-muted"
                    />
                  )}
                  {!within && !center && (
                    <span
                      aria-hidden="true"
                      className={cn(
                        'mt-1.5 size-2 shrink-0 rounded-full',
                        n.read_at ? 'bg-transparent' : 'bg-brand-500',
                      )}
                    />
                  )}
                  <span className="min-w-0 flex-1">
                    <span className={cn('block text-body', !n.read_at && 'font-semibold')}>
                      {n.title}
                      {!n.read_at && <span className="sr-only"> (chưa đọc)</span>}
                    </span>
                    <span className="block text-caption text-fg-muted">
                      {within ? noticeTime(n.created_at, now) : timeAgo(n.created_at, now)}
                    </span>
                  </span>
                  {(within || center) && !n.read_at && (
                    <span
                      aria-hidden="true"
                      className="mt-1.5 size-2 shrink-0 rounded-full bg-brand-500"
                    />
                  )}
                </button>
              </li>
            ))}
          </ul>
        )}
      </div>
      {allPath && (
        <div className="border-t border-border p-2">
          <Link
            to={allPath}
            onClick={() => setOpen(false)}
            className="focus-ring flex items-center justify-center gap-1 rounded-control bg-surface-subtle p-2 font-semibold hover:bg-hover"
          >
            Xem tất cả thông báo
            <Icon name="arrowRight" size={16} />
          </Link>
        </div>
      )}
    </Popover>
  );
}
