// Trung tâm chuông của cổng CRM (Q-197): hỏi app.notification_poll khoảng 30 giây một lần, cập nhật số trên chuông và tiêu đề tab,
// kêu một lần cho cả lô (chỉ một tab), hiện ô nổi góc dưới phải (khung o_noi, o_noi_gop), dải «Bật tiếng» khi trình duyệt chặn
// (khung bi_chan_tieng). Âm lượng, tắt tiếng tạm lưu ở máy chủ (app.save_notification_pref). Cổng Giáo viên không dùng phần này:
// chuông ở đó giữ hành vi cũ (Chat 13:41).
import { useQueryClient } from '@tanstack/react-query';
import { useCallback, useEffect, useMemo, useRef, useState, type ReactNode } from 'react';
import { useNavigate } from 'react-router';
import { rpc, useDb } from '../lib/db';
import { Button } from '../ui/Button';
import { Alert } from '../ui/Feedback';
import { Icon } from '../ui/icons';
import { crmNoticeIcon } from './notificationLogic';
import { useNotificationPath } from './useNotificationPath';
import { NotificationCenterCtx, useNotificationCenter } from './notificationCenterContext';
import {
  batchTitle,
  browserStore,
  chimePlayer,
  claimChimeLocked,
  pickBatch,
  titleWithCount,
  type PollItem,
  type PollResult,
} from './notificationSound';

/** Danh sách Thông báo CRM lọc Chưa đọc (NotificationListPage đọc ?chua-doc=1). */
const CRM_NOTIFICATIONS_UNREAD = '/crm/thong-bao?chua-doc=1';

const POLL_MS = 30_000; // allow-number: chu kỳ hỏi chuông (Q-197: chậm tối đa khoảng 1 phút), không phải số nghiệp vụ
const SEEN_MAX = 500; // allow-number: giữ chừng này id đã thấy để bỏ dòng trùng do máy chủ lùi mốc
interface Toast {
  key: string;
  items: PollItem[];
}

export function NotificationCenter({
  kindName,
  children,
}: {
  /** Tên loại thông báo (danh mục NOTIFICATION_KIND) cho ô nổi gộp «5 cơ hội mới». */
  kindName: (kind: string) => string | null;
  children: ReactNode;
}) {
  const supabase = useDb();
  const client = useQueryClient();
  const navigate = useNavigate();
  const pathFor = useNotificationPath();
  const since = useRef<string | null>(null);
  const seen = useRef<Set<string>>(new Set());
  const baseTitle = useRef<string>(typeof document === 'undefined' ? 'HMT' : document.title);
  const [volume, setVolume] = useState(80); // allow-number: âm lượng mặc định như máy chủ, thay ngay ở lần hỏi đầu
  const [muteUntil, setMuteUntil] = useState<Date | null>(null);
  const [blocked, setBlocked] = useState(false);
  const [toast, setToast] = useState<Toast | null>(null);

  const apply = useCallback(
    async (r: PollResult) => {
      since.current = r.next_since;
      setVolume(r.volume);
      setMuteUntil(r.mute_until ? new Date(r.mute_until) : null);
      client.setQueryData(['notification-unread'], r.unread);
      document.title = titleWithCount(baseTitle.current, r.unread);
      const batch = pickBatch(r.items, seen.current);
      for (const i of batch.fresh) seen.current.add(i.id);
      if (seen.current.size > SEEN_MAX) seen.current = new Set(r.items.map((i) => i.id));
      if (batch.fresh.length === 0 || !batch.key) return;
      void client.invalidateQueries({ queryKey: ['notification-list'] });
      // Luật một tab: tab giành được lô mới kêu và hiện ô nổi; tab khác chỉ cập nhật số.
      if (!(await claimChimeLocked(browserStore, batch.key))) return;
      setToast({ key: batch.key, items: batch.fresh });
      if (batch.chime && chimePlayer.play(r.volume, batch.sound) === 'blocked') setBlocked(true);
    },
    [client],
  );

  useEffect(() => {
    let stop = false;
    const tick = async () => {
      try {
        const r = await rpc<PollResult>(supabase, 'notification_poll', { p_since: since.current });
        if (!stop) await apply(r);
      } catch {
        // Lỗi mạng: lần hỏi sau thử lại; số trên chuông giữ nguyên.
      }
    };
    void tick();
    const id = window.setInterval(() => void tick(), POLL_MS);
    const title = baseTitle.current;
    return () => {
      stop = true;
      window.clearInterval(id);
      document.title = title;
    };
  }, [supabase, apply]);

  // Lần bấm đầu trên trang mở khoá tiếng (trình duyệt chỉ cho phát sau thao tác người dùng), dải «Bật tiếng» tự ẩn.
  useEffect(() => {
    const onFirst = () => {
      void chimePlayer.unlock().then((ok) => ok && setBlocked(false));
    };
    window.addEventListener('pointerdown', onFirst, { once: true });
    window.addEventListener('keydown', onFirst, { once: true });
    return () => {
      window.removeEventListener('pointerdown', onFirst);
      window.removeEventListener('keydown', onFirst);
    };
  }, []);

  const savePref = useCallback(
    async (v: number, until: Date | null) => {
      await rpc(supabase, 'save_notification_pref', {
        p_volume: v,
        p_mute_until: until ? until.toISOString() : null,
      });
      setVolume(v);
      setMuteUntil(until);
    },
    [supabase],
  );

  const preview = useCallback(async (v: number) => {
    if (await chimePlayer.unlock()) {
      setBlocked(false);
      chimePlayer.play(v, null);
    }
  }, []);

  const enableSound = useCallback(() => {
    void chimePlayer.unlock().then((ok) => ok && setBlocked(false));
  }, []);

  const value = useMemo(
    () => ({ volume, muteUntil, savePref, preview, blocked, enableSound }),
    [volume, muteUntil, savePref, preview, blocked, enableSound],
  );

  function openToast(t: Toast) {
    setToast(null);
    const only = t.items.length === 1 ? t.items[0] : undefined;
    // Ô nổi gộp: mở danh sách Thông báo lọc Chưa đọc (Chat 13:41; màn /crm/thong-bao đọc ?chua-doc=1).
    if (!only) {
      void navigate(CRM_NOTIFICATIONS_UNREAD);
      return;
    }
    const path = pathFor(only);
    void rpc<number>(supabase, 'mark_notifications_read', { p_id: only.id }).finally(() => {
      void client.invalidateQueries({ queryKey: ['notification-unread'] });
      void client.invalidateQueries({ queryKey: ['notification-list'] });
    });
    if (path) void navigate(path);
  }

  return (
    <NotificationCenterCtx.Provider value={value}>
      {children}
      {toast && (
        <div
          role="status"
          aria-live="polite"
          className="fixed right-5 bottom-5 z-40 flex w-96 max-w-[calc(100vw-2.5rem)] flex-col gap-3 rounded-box border border-border bg-surface p-4 shadow-2"
        >
          <p className="flex items-start gap-2 font-semibold">
            <Icon
              name={crmNoticeIcon(toast.items[0]?.kind ?? '')}
              size={16}
              className="mt-0.5 shrink-0 text-brand-600"
            />
            {batchTitle(toast.items, kindName)}
          </p>
          <div className="flex gap-2 pl-6">
            <Button variant="primary" size="sm" onClick={() => openToast(toast)}>
              Mở
            </Button>
            <Button size="sm" onClick={() => setToast(null)}>
              Đóng
            </Button>
          </div>
        </div>
      )}
    </NotificationCenterCtx.Provider>
  );
}

/** Dải nhắc khi trình duyệt chặn tiếng (khung bi_chan_tieng, kịch bản mục 6): đầu vùng nội dung, trên tiêu đề trang. */
export function BlockedSoundBanner() {
  const center = useNotificationCenter();
  if (!center?.blocked) return null;
  return (
    <Alert tone="warning" className="mb-4">
      <span className="flex flex-wrap items-center gap-3">
        Trình duyệt đang chặn tiếng chuông. Bấm để bật
        <Button variant="primary" size="sm" onClick={center.enableSound}>
          Bật tiếng
        </Button>
      </span>
    </Alert>
  );
}
